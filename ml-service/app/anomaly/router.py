"""Anomaly scoring API endpoint."""

import logging
import math

import numpy as np
from fastapi import APIRouter

from app.anomaly.service import anomaly_service
from app.models.schemas import AnomalyRequest, AnomalyResponse, ScanFeatures

logger = logging.getLogger(__name__)
router = APIRouter()


def _to_vector(f: ScanFeatures) -> np.ndarray:
    ts = float(f.timestamp_epoch) if f.timestamp_epoch is not None else math.nan
    return np.array([
        f.time_of_day,
        f.day_of_week,
        f.location_lat,
        f.location_lon,
        f.face_similarity,
        ts,
    ], dtype=float)


@router.post("/score", response_model=AnomalyResponse)
async def score_anomaly(request: AnomalyRequest):
    """Score a scan's behavioral features using stateless or in-memory per-student history."""
    features = _to_vector(request.scan_features)
    external_history = (
        [_to_vector(item) for item in request.history]
        if request.history is not None
        else None
    )

    anomaly_score, is_anomalous, reason = anomaly_service.score(
        student_id=request.student_id,
        features=features,
        external_history=external_history,
    )

    logger.info(
        "Anomaly score for student %s: %.4f (anomalous=%s)",
        request.student_id,
        anomaly_score,
        is_anomalous,
    )

    return AnomalyResponse(
        anomaly_score=anomaly_score,
        is_anomalous=is_anomalous,
        reason=reason,
    )
