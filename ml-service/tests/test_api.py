"""
Unit and integration tests for SecureAttend ML Microservice.
Tests health endpoint, internal API key guard, strict single-face enrollment,
MiniFASNetV2 ONNX anti-spoof liveness, and calibrated behavioral anomaly scoring.
"""

from types import SimpleNamespace
from unittest.mock import MagicMock, patch

from fastapi.testclient import TestClient
import numpy as np

from app.face.service import FaceService
from app.main import app

client = TestClient(app)


def test_health_endpoint_reflects_model_state():
    """Health check returns 200 when loaded and 503 when model is missing."""
    with patch("app.main.FaceService.is_loaded", return_value=True), patch(
        "app.main.FaceService.is_liveness_model_loaded", return_value=True
    ):
        response = client.get("/health")
        assert response.status_code == 200
        assert response.json()["model_loaded"] is True
        assert response.json()["liveness_model_loaded"] is True

    with patch("app.main.FaceService.is_loaded", return_value=False):
        response = client.get("/health")
        assert response.status_code == 503
        assert response.json()["status"] == "unhealthy"


def test_internal_api_key_enforced_when_configured(monkeypatch):
    """Requests without matching X-Internal-API-Key are rejected when configured."""
    monkeypatch.setenv("ML_INTERNAL_API_KEY", "test-secret-key-min-16-chars")
    payload = {
        "student_id": "auth-test-001",
        "scan_features": {
            "time_of_day": 9.5,
            "day_of_week": 1,
            "location_lat": 28.5355,
            "location_lon": 77.3910,
            "face_similarity": 0.88,
        },
    }

    assert client.post("/api/anomaly/score", json=payload).status_code == 401
    assert (
        client.post(
            "/api/anomaly/score",
            json=payload,
            headers={"X-Internal-API-Key": "wrong-key"},
        ).status_code
        == 401
    )
    assert (
        client.post(
            "/api/anomaly/score",
            json=payload,
            headers={"X-Internal-API-Key": "test-secret-key-min-16-chars"},
        ).status_code
        == 200
    )


def test_enrollment_rejects_multiple_faces_and_accepts_single_face():
    """Enrollment rejects multiple faces or low quality and accepts a clean single face."""
    vec = np.zeros(512, dtype=np.float32)
    vec[0] = 1.0
    good_face = SimpleNamespace(
        bbox=[100.0, 100.0, 320.0, 380.0],
        det_score=0.95,
        normed_embedding=vec,
    )
    second_face = SimpleNamespace(
        bbox=[350.0, 120.0, 480.0, 300.0],
        det_score=0.88,
        normed_embedding=vec,
    )
    mock_app = MagicMock()
    dummy_img = np.zeros((480, 640, 3), dtype=np.uint8)

    with patch("app.face.service._face_app", mock_app):
        mock_app.get.return_value = [good_face, second_face]
        emb, err = FaceService.extract_enrollment_embedding(dummy_img)
        assert emb is None
        assert "Multiple faces" in err

        mock_app.get.return_value = [good_face]
        emb, err = FaceService.extract_enrollment_embedding(dummy_img)
        assert emb is not None
        assert err is None


def test_minifasnet_onnx_liveness_live_vs_spoof():
    """Single-pass verification enforces MiniFASNetV2 ONNX anti-spoof probabilities."""
    vec = np.zeros(512, dtype=np.float32)
    vec[0] = 1.0
    fake_face = SimpleNamespace(
        bbox=[100.0, 100.0, 300.0, 350.0],
        det_score=0.95,
        pose=[2.0, -3.0, 1.0],
        normed_embedding=vec,
    )
    mock_app = MagicMock()
    mock_app.get.return_value = [fake_face]
    dummy_img = np.full((480, 640, 3), 200, dtype=np.uint8)

    mock_session = MagicMock()

    with patch("app.face.service._face_app", mock_app), patch(
        "app.face.service._liveness_session", mock_session
    ), patch("app.face.service._liveness_input_name", "input"):
        # Live prediction (Silent-Face upstream class 1 is real/live)
        mock_session.run.return_value = [np.array([[-1.0, 3.5, -1.0]], dtype=np.float32)]
        match, sim, liveness_ok, detail = FaceService.verify_face_and_liveness(
            image=dummy_img,
            stored_embedding=vec,
            similarity_threshold=0.55,
        )
        assert mock_app.get.call_count == 1
        assert match is True
        assert sim == 1.0
        assert liveness_ok is True
        assert "Liveness OK" in detail
        # Verify raw BGR [0, 255] float32 scaling (no /255 normalization)
        passed_tensor = mock_session.run.call_args[0][1]["input"]
        assert passed_tensor.shape == (1, 3, 80, 80)
        assert float(passed_tensor.max()) > 1.0

        # Print spoof prediction (class 0 highest)
        mock_session.run.return_value = [np.array([[3.5, -1.0, -1.0]], dtype=np.float32)]
        match, sim, liveness_ok, detail = FaceService.verify_face_and_liveness(
            image=dummy_img,
            stored_embedding=vec,
            similarity_threshold=0.55,
        )
        assert liveness_ok is False
        assert "Anti-spoof check failed" in detail

        # Replay spoof prediction (class 2 highest)
        mock_session.run.return_value = [np.array([[-1.5, 0.2, 3.0]], dtype=np.float32)]
        match, sim, liveness_ok, detail = FaceService.verify_face_and_liveness(
            image=dummy_img,
            stored_embedding=vec,
            similarity_threshold=0.55,
        )
        assert liveness_ok is False
        assert "Anti-spoof check failed" in detail


def test_anomaly_cold_start():
    """Cold start: students with < 5 historical scans get 0.0 anomaly score."""
    payload = {
        "student_id": "test-student-cold-start-001",
        "scan_features": {
            "time_of_day": 9.5,
            "day_of_week": 1,
            "location_lat": 28.5355,
            "location_lon": 77.3910,
            "face_similarity": 0.88,
        },
    }
    response = client.post("/api/anomaly/score", json=payload)
    assert response.status_code == 200
    data = response.json()
    assert data["anomaly_score"] == 0.0
    assert data["is_anomalous"] is False
    assert "Insufficient history" in data["reason"]


def test_anomaly_stateless_scoring_normal_vs_extreme_and_velocity():
    """Calibrated scorer keeps normal scans low and flags extreme anomalies and impossible travel."""
    base_ts = 1_760_000_000.0
    history = [
        {
            "time_of_day": 9.0 + (i * 0.05),
            "day_of_week": i % 5,
            "location_lat": 28.5355,
            "location_lon": 77.3910,
            "face_similarity": 0.90,
            "timestamp_epoch": base_ts + i * 86400,
        }
        for i in range(6)
    ]

    # Normal morning scan in Delhi
    normal_resp = client.post(
        "/api/anomaly/score",
        json={
            "student_id": "stateless-student-001",
            "scan_features": {
                "time_of_day": 9.1,
                "day_of_week": 2,
                "location_lat": 28.5356,
                "location_lon": 77.3911,
                "face_similarity": 0.89,
                "timestamp_epoch": base_ts + 6 * 86400,
            },
            "history": history,
        },
    )
    assert normal_resp.status_code == 200
    assert normal_resp.json()["is_anomalous"] is False
    assert normal_resp.json()["anomaly_score"] < 0.25

    # Extreme 3 AM Mumbai + 0.35 face similarity
    extreme_resp = client.post(
        "/api/anomaly/score",
        json={
            "student_id": "stateless-student-001",
            "scan_features": {
                "time_of_day": 3.0,
                "day_of_week": 6,
                "location_lat": 19.0760,
                "location_lon": 72.8777,
                "face_similarity": 0.35,
                "timestamp_epoch": base_ts + 6 * 86400,
            },
            "history": history,
        },
    )
    assert extreme_resp.status_code == 200
    extreme_data = extreme_resp.json()
    assert extreme_data["is_anomalous"] is True
    assert extreme_data["anomaly_score"] > 0.7

    # Impossible travel velocity (25km hop in 5 minutes)
    last_ts = history[-1]["timestamp_epoch"]
    vel_resp = client.post(
        "/api/anomaly/score",
        json={
            "student_id": "stateless-student-001",
            "scan_features": {
                "time_of_day": 9.25,
                "day_of_week": 1,
                "location_lat": 28.7600,
                "location_lon": 77.3910,
                "face_similarity": 0.88,
                "timestamp_epoch": last_ts + 300.0,
            },
            "history": history,
        },
    )
    assert vel_resp.status_code == 200
    vel_data = vel_resp.json()
    assert vel_data["is_anomalous"] is True
    assert "impossible travel speed" in vel_data["reason"]


def test_face_verify_missing_fields_validation():
    """Face verify validates required fields."""
    response = client.post("/api/face/verify", json={})
    assert response.status_code == 422
