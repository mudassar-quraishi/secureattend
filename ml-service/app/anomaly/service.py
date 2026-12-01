"""
Multi-signal behavioral anomaly detection service.

Combines calibrated statistical risk checks (robust MAD drop on face similarity,
Haversine centroid distance + impossible travel velocity, and cyclic schedule timing)
with standardized IsolationForest confirmation once sufficient history (n >= 20) exists.

Supports stateless scoring when verified PRESENT scan history is supplied by the backend,
and bounded in-memory buffers when called standalone.
"""

from collections import defaultdict, deque
import logging
import math
from typing import Deque, Dict, List, Optional, Tuple

import numpy as np
from sklearn.ensemble import IsolationForest
from sklearn.preprocessing import StandardScaler

logger = logging.getLogger(__name__)

MIN_HISTORY_SIZE = 5
IFOREST_MIN_SAMPLES = 20
MAX_IN_MEMORY_HISTORY = 100
ANOMALY_FLAG_THRESHOLD = 0.7


def _haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371.0
    d_lat = math.radians(lat2 - lat1)
    d_lon = math.radians(lon2 - lon1)
    a = (
        math.sin(d_lat / 2.0) ** 2
        + math.cos(math.radians(lat1))
        * math.cos(math.radians(lat2))
        * math.sin(d_lon / 2.0) ** 2
    )
    return 2.0 * r * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))


def _pad_vector(vec: np.ndarray) -> np.ndarray:
    """Ensure vector has 6 columns [hour, dow, lat, lon, sim, ts_epoch]."""
    arr = np.asarray(vec, dtype=float)
    if arr.shape[0] >= 6:
        return arr[:6]
    padded = np.full(6, math.nan, dtype=float)
    padded[: arr.shape[0]] = arr
    return padded


class AnomalyService:
    """Per-student behavioral anomaly scorer."""

    def __init__(self):
        self._history: Dict[str, Deque[np.ndarray]] = defaultdict(
            lambda: deque(maxlen=MAX_IN_MEMORY_HISTORY)
        )

    def add_to_history(self, student_id: str, features: np.ndarray):
        """Append a feature vector to bounded standalone memory history."""
        self._history[student_id].append(_pad_vector(features))

    def score(
        self,
        student_id: str,
        features: np.ndarray,
        external_history: Optional[List[np.ndarray]] = None,
    ) -> Tuple[float, bool, str]:
        """
        Score a scan's behavioral features in [0.0, 1.0].
        When `external_history` is passed, scores purely statelessly without mutating memory.
        """
        cur = _pad_vector(features)

        if external_history is not None:
            hist_list = [_pad_vector(v) for v in external_history[-MAX_IN_MEMORY_HISTORY:]]
            if len(hist_list) < MIN_HISTORY_SIZE:
                return (
                    0.0,
                    False,
                    f"Insufficient history ({len(hist_list) + 1}/{MIN_HISTORY_SIZE} scans) — defaulting to normal",
                )
            return self._evaluate_behavior(student_id, cur, hist_list)

        hist_list = list(self._history.get(student_id, []))
        if len(hist_list) < MIN_HISTORY_SIZE:
            self.add_to_history(student_id, cur)
            return (
                0.0,
                False,
                f"Insufficient history ({len(hist_list) + 1}/{MIN_HISTORY_SIZE} scans) — defaulting to normal",
            )

        score, is_anomalous, reason = self._evaluate_behavior(student_id, cur, hist_list)
        if not is_anomalous:
            self.add_to_history(student_id, cur)
        return score, is_anomalous, reason

    def _evaluate_behavior(
        self,
        student_id: str,
        cur: np.ndarray,
        hist_list: List[np.ndarray],
    ) -> Tuple[float, bool, str]:
        try:
            H = np.vstack(hist_list)
            reasons: List[str] = []

            # 1. Face similarity drop below student's personal rolling baseline
            cur_sim = float(cur[4])
            med_sim = float(np.median(H[:, 4]))
            mad_sim = float(np.median(np.abs(H[:, 4] - med_sim)))
            sim_drop = med_sim - cur_sim
            face_risk = 0.0
            if sim_drop > 0.12:
                scale = max(0.05, 1.4826 * mad_sim)
                z_drop = sim_drop / scale
                face_risk = min(0.85, 0.25 + 0.15 * max(0.0, z_drop - 1.5))
                reasons.append(
                    f"lower-than-typical face similarity ({cur_sim:.2f} vs baseline {med_sim:.2f})"
                )

            # 2. Location centroid shift & impossible travel velocity
            cur_lat, cur_lon = float(cur[2]), float(cur[3])
            med_lat = float(np.median(H[:, 2]))
            med_lon = float(np.median(H[:, 3]))
            centroid_km = _haversine_km(med_lat, med_lon, cur_lat, cur_lon)

            centroid_risk = 0.0
            if centroid_km > 5.0:
                centroid_risk = min(0.80, 0.45 + 0.06 * math.log1p(centroid_km - 5.0))
                reasons.append(f"unusual scan location ({centroid_km:.1f}km from baseline)")
            elif centroid_km > 1.5:
                centroid_risk = 0.25
                reasons.append(f"different campus zone ({centroid_km:.1f}km from baseline)")

            velocity_risk = 0.0
            cur_ts = float(cur[5])
            prev_ts = float(H[-1, 5])
            if not math.isnan(cur_ts) and not math.isnan(prev_ts) and cur_ts > prev_ts:
                hop_km = _haversine_km(float(H[-1, 2]), float(H[-1, 3]), cur_lat, cur_lon)
                dt_hours = (cur_ts - prev_ts) / 3600.0
                speed_kmh = hop_km / max(dt_hours, 1e-4)
                if hop_km > 2.0 and speed_kmh > 120.0:
                    velocity_risk = min(0.90, 0.65 + 0.10 * min(2.5, (speed_kmh - 120.0) / 100.0))
                    reasons.append(f"impossible travel speed ({hop_km:.1f}km in {dt_hours * 60:.0f}m)")

            geo_risk = max(centroid_risk, velocity_risk)

            # 3. Cyclic scan time deviation & off-hours check
            cur_hour = float(cur[0])
            med_hour = float(np.median(H[:, 0]))
            raw_diff = abs(cur_hour - med_hour)
            hour_diff = min(raw_diff, 24.0 - raw_diff)

            time_risk = 0.0
            if hour_diff > 2.5:
                time_risk = min(0.40, 0.12 * (hour_diff - 2.0))
                reasons.append(f"unusual scan time (Δ{hour_diff:.1f}h from baseline)")
            if (cur_hour < 6.0 or cur_hour >= 23.0) and (6.0 <= med_hour < 22.0):
                time_risk = min(0.55, time_risk + 0.25)
                if not any("unusual scan time" in r for r in reasons):
                    reasons.append(f"off-hours scan ({cur_hour:.1f}h)")

            # 4. Optional standardized IsolationForest boost when sample size is sufficient (n >= 20)
            iforest_risk = 0.0
            if len(H) >= IFOREST_MIN_SAMPLES:
                iforest_risk = self._iforest_tail_bonus(H, cur)

            combined = 1.0 - (1.0 - face_risk) * (1.0 - geo_risk) * (1.0 - time_risk)
            final_score = round(min(1.0, max(0.0, combined + iforest_risk)), 4)
            is_anomalous = final_score > ANOMALY_FLAG_THRESHOLD

            if is_anomalous:
                explanation = f"Anomaly detected: {', '.join(reasons)}" if reasons else "Anomaly detected: behavioral pattern deviates from history"
            elif final_score >= 0.45:
                explanation = f"Moderately unusual ({'; '.join(reasons)})" if reasons else "Moderately unusual scan pattern"
            elif final_score >= 0.20:
                explanation = "Slightly unusual timing or location"
            else:
                explanation = "Normal behavior pattern"

            return final_score, is_anomalous, explanation
        except Exception as e:
            logger.error("Anomaly scoring error for student %s: %s", student_id, str(e))
            return 0.0, False, f"Scoring error: {str(e)} — defaulting to normal"

    def _iforest_tail_bonus(self, H: np.ndarray, cur: np.ndarray) -> float:
        """Secondary standardized IsolationForest confirmation for rich histories (n >= 20)."""
        try:
            def _featurize(rows: np.ndarray) -> np.ndarray:
                angles = 2.0 * np.pi * (rows[:, 0] / 24.0)
                return np.column_stack([
                    np.sin(angles),
                    np.cos(angles),
                    rows[:, 1],
                    rows[:, 2],
                    rows[:, 3],
                    rows[:, 4],
                ])

            X_hist = _featurize(H)
            X_cur = _featurize(cur.reshape(1, -1))
            scaler = StandardScaler()
            X_hist_s = scaler.fit_transform(X_hist)
            X_cur_s = scaler.transform(X_cur)

            model = IsolationForest(n_estimators=100, contamination=0.05, random_state=42)
            model.fit(X_hist_s)
            raw = float(model.decision_function(X_cur_s)[0])
            if raw < 0.0:
                return min(0.20, abs(raw) * 0.6)
            return 0.0
        except Exception:
            return 0.0


anomaly_service = AnomalyService()
