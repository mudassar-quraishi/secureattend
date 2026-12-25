"""
Face verification service using InsightFace (buffalo_s) + MiniFASNetV2 ONNX anti-spoofing.

Provides:
- Strict single-face enrollment detection and embedding extraction
- Single-pass face detection, embedding comparison, and anti-spoofing liveness check
"""

import base64
import logging
import os
from typing import List, Optional, Tuple

import cv2
import numpy as np

logger = logging.getLogger(__name__)

MAX_IMAGE_BYTES = 5 * 1024 * 1024  # 5 MB upper bound
DEFAULT_LIVENESS_THRESHOLD = float(os.getenv("LIVENESS_THRESHOLD", "0.55"))

# Model instances (loaded once on startup)
_face_app = None
_liveness_session = None
_liveness_input_name: Optional[str] = None


def _softmax(logits: np.ndarray) -> np.ndarray:
    shifted = logits - np.max(logits)
    exp = np.exp(shifted)
    return exp / np.sum(exp)


class FaceService:
    """Singleton service wrapping InsightFace and MiniFASNetV2 ONNX liveness."""

    @staticmethod
    def initialize():
        """Load InsightFace buffalo_s and MiniFASNetV2 ONNX models on startup."""
        global _face_app, _liveness_session, _liveness_input_name
        model_root = os.path.expanduser(os.getenv("INSIGHTFACE_HOME", "~/.insightface"))

        try:
            from insightface.app import FaceAnalysis

            _face_app = FaceAnalysis(
                name="buffalo_s",
                root=model_root,
                providers=["CPUExecutionProvider"],
            )
            _face_app.prepare(ctx_id=-1, det_size=(640, 640))
            logger.info("InsightFace buffalo_s model loaded successfully from %s", model_root)
        except Exception as e:
            logger.error("Failed to load InsightFace model: %s", str(e))
            logger.warning("Running in DEGRADED mode — face operations will return errors")
            _face_app = None

        liveness_path = os.path.expanduser(
            os.getenv("LIVENESS_MODEL_PATH", os.path.join(model_root, "minifasnet_v2.onnx"))
        )
        if os.path.isfile(liveness_path):
            try:
                import onnxruntime as ort

                _liveness_session = ort.InferenceSession(
                    liveness_path,
                    providers=["CPUExecutionProvider"],
                )
                _liveness_input_name = _liveness_session.get_inputs()[0].name
                logger.info("MiniFASNetV2 ONNX anti-spoof model loaded from %s", liveness_path)
            except Exception as e:
                logger.warning("Failed to load MiniFASNetV2 ONNX model (%s): %s", liveness_path, str(e))
                _liveness_session = None
                _liveness_input_name = None
        else:
            logger.warning(
                "MiniFASNetV2 ONNX model not found at %s — falling back to geometric liveness heuristics",
                liveness_path,
            )
            _liveness_session = None
            _liveness_input_name = None

    @staticmethod
    def is_loaded() -> bool:
        return _face_app is not None

    @staticmethod
    def is_liveness_model_loaded() -> bool:
        return _liveness_session is not None

    @staticmethod
    def decode_image(image_bytes: bytes) -> Optional[np.ndarray]:
        """Decode raw image bytes to an OpenCV BGR numpy array."""
        if not image_bytes or len(image_bytes) > MAX_IMAGE_BYTES:
            logger.warning("Image rejected due to empty or oversized payload (%d bytes)", len(image_bytes))
            return None
        try:
            nparr = np.frombuffer(image_bytes, np.uint8)
            img = cv2.imdecode(nparr, cv2.IMREAD_COLOR)
            if img is None:
                logger.warning("Failed to decode image")
                return None
            return img
        except Exception as e:
            logger.error("Image decode error: %s", str(e))
            return None

    @staticmethod
    def decode_base64_image(b64_string: str) -> Optional[np.ndarray]:
        """Decode a base64-encoded image string to OpenCV array."""
        if not b64_string or len(b64_string) > int(MAX_IMAGE_BYTES * 1.4):
            logger.warning("Base64 payload missing or exceeds maximum allowed size")
            return None
        try:
            image_bytes = base64.b64decode(b64_string, validate=True)
            return FaceService.decode_image(image_bytes)
        except Exception as e:
            logger.error("Base64 decode error: %s", str(e))
            return None

    @staticmethod
    def _detect_largest_face(image: np.ndarray):
        """Run single inference pass to locate the largest face in the image."""
        if _face_app is None:
            logger.error("Face model not loaded")
            return None
        faces = _face_app.get(image)
        if not faces:
            return None
        if len(faces) > 1:
            logger.warning("Scan image contained %d faces; selecting largest foreground face", len(faces))
        return max(faces, key=lambda f: (f.bbox[2] - f.bbox[0]) * (f.bbox[3] - f.bbox[1]))

    @staticmethod
    def extract_embedding(image: np.ndarray) -> Optional[np.ndarray]:
        """Detect faces and return the largest face embedding (non-strict helper)."""
        largest_face = FaceService._detect_largest_face(image)
        if largest_face is None:
            return None
        return largest_face.normed_embedding

    @staticmethod
    def extract_enrollment_embedding(image: np.ndarray) -> Tuple[Optional[np.ndarray], Optional[str]]:
        """
        Strict enrollment extractor:
        - Requires exactly 1 face (rejects 0 or >= 2 faces)
        - Rejects low confidence or distant faces
        """
        if _face_app is None:
            return None, "Face model not loaded"

        faces = _face_app.get(image)
        if not faces:
            return None, "No face detected in the image. Ensure a clear, well-lit face photo."

        if len(faces) > 1:
            return None, "Multiple faces detected. Please ensure only your face is in frame."

        face = faces[0]
        if face.det_score < 0.6:
            return None, f"Face detection confidence too low ({face.det_score:.2f}). Improve lighting and face the camera."

        bbox_w = face.bbox[2] - face.bbox[0]
        bbox_h = face.bbox[3] - face.bbox[1]
        image_area = max(1, image.shape[0] * image.shape[1])
        if (bbox_w * bbox_h) / image_area < 0.03:
            return None, "Face is too small in the frame. Move closer to the camera for enrollment."

        return face.normed_embedding, None

    @staticmethod
    def compute_similarity(embedding1: np.ndarray, embedding2: np.ndarray) -> float:
        """Compute cosine similarity between two L2-normalized embeddings."""
        similarity = float(np.dot(embedding1, embedding2))
        return max(0.0, min(1.0, similarity))

    @staticmethod
    def _crop_for_minifasnet(image: np.ndarray, bbox, scale: float = 2.7, out_size: Tuple[int, int] = (80, 80)) -> np.ndarray:
        """Crop face with 2.7x context scale margin matching Silent-Face-Anti-Spoofing CropImage._get_new_box."""
        src_h, src_w = image.shape[:2]
        x1, y1, x2, y2 = float(bbox[0]), float(bbox[1]), float(bbox[2]), float(bbox[3])
        box_w = max(1.0, x2 - x1)
        box_h = max(1.0, y2 - y1)

        eff_scale = min((src_h - 1) / box_h, min((src_w - 1) / box_w, scale))
        new_w = box_w * eff_scale
        new_h = box_h * eff_scale

        center_x = x1 + box_w / 2.0
        center_y = y1 + box_h / 2.0

        left = center_x - new_w / 2.0
        top = center_y - new_h / 2.0
        right = center_x + new_w / 2.0
        bottom = center_y + new_h / 2.0

        if left < 0:
            right -= left
            left = 0.0
        if top < 0:
            bottom -= top
            top = 0.0
        if right > src_w - 1:
            left -= right - src_w + 1
            right = float(src_w - 1)
        if bottom > src_h - 1:
            top -= bottom - src_h + 1
            bottom = float(src_h - 1)

        left_i = max(0, int(left))
        top_i = max(0, int(top))
        right_i = min(src_w - 1, int(right))
        bottom_i = min(src_h - 1, int(bottom))

        crop = image[top_i : bottom_i + 1, left_i : right_i + 1]
        if crop.size == 0:
            crop = image
        return cv2.resize(crop, out_size)

    @staticmethod
    def _run_minifasnet_liveness(image: np.ndarray, bbox) -> Tuple[float, float, float]:
        """Run MiniFASNetV2 ONNX model returning (live_prob, print_prob, replay_prob).

        Upstream minivision-ai/Silent-Face-Anti-Spoofing weights expect raw BGR float32
        pixels in [0, 255] (no /255 scaling; see src/data_io/functional.py) and output
        logits in order [fake_0/print, real/live, fake_2/replay] (see test.py: label == 1 is real).
        """
        crop = FaceService._crop_for_minifasnet(image, bbox)
        blob = crop.astype(np.float32)
        blob = np.transpose(blob, (2, 0, 1))
        tensor = np.expand_dims(blob, axis=0)

        outputs = _liveness_session.run(None, {_liveness_input_name: tensor})
        probs = _softmax(outputs[0][0])
        return float(probs[1]), float(probs[0]), float(probs[2])

    @staticmethod
    def _evaluate_liveness(face, image: np.ndarray) -> Tuple[bool, str]:
        """Run geometric quality gates, pose bounds, and passive MiniFASNetV2 anti-spoof inference."""
        if face.det_score < 0.5:
            return False, f"Low detection confidence ({face.det_score:.2f})"

        bbox_width = face.bbox[2] - face.bbox[0]
        bbox_height = face.bbox[3] - face.bbox[1]
        if bbox_width <= 0 or bbox_height <= 0:
            return False, "Invalid face bounding box dimensions"

        aspect_ratio = bbox_width / bbox_height
        if aspect_ratio < 0.3 or aspect_ratio > 1.5:
            return False, f"Unusual face aspect ratio ({aspect_ratio:.2f}) — possible photo"

        image_area = image.shape[0] * image.shape[1]
        face_area = bbox_width * bbox_height
        if image_area <= 0 or (face_area / image_area) < 0.02:
            return False, "Face too small relative to frame — possible photo-of-photo"

        pose_desc = ""
        if hasattr(face, "pose") and face.pose is not None:
            pitch, yaw, roll = face.pose
            if abs(pitch) > 45.0 or abs(yaw) > 45.0 or abs(roll) > 35.0:
                return (
                    False,
                    f"Extreme face angle (pitch={pitch:.1f}°, yaw={yaw:.1f}°, roll={roll:.1f}°) — look directly at camera",
                )
            pose_desc = f", pose: pitch={pitch:.1f}°, yaw={yaw:.1f}°, roll={roll:.1f}°"

        if _liveness_session is not None and _liveness_input_name is not None:
            try:
                live_prob, print_prob, replay_prob = FaceService._run_minifasnet_liveness(image, face.bbox)
                if live_prob < DEFAULT_LIVENESS_THRESHOLD:
                    return (
                        False,
                        f"Anti-spoof check failed (live={live_prob:.2f}, print={print_prob:.2f}, replay={replay_prob:.2f})",
                    )
                return (
                    True,
                    f"Liveness OK (live={live_prob:.2f}, det={face.det_score:.2f}{pose_desc})",
                )
            except Exception as e:
                logger.error("MiniFASNetV2 inference error: %s", str(e))
                return False, "Anti-spoof inference error — flagged for manual review"

        return True, f"Liveness heuristic OK (det={face.det_score:.2f}{pose_desc}; ONNX anti-spoof unavailable)"

    @staticmethod
    def check_liveness(image: np.ndarray) -> Tuple[bool, str]:
        """Standalone liveness check (delegates to single-pass detector + evaluator)."""
        if _face_app is None:
            return False, "Face model not loaded"
        face = FaceService._detect_largest_face(image)
        if face is None:
            return False, "No face detected for liveness check"
        return FaceService._evaluate_liveness(face, image)

    @staticmethod
    def verify_face_and_liveness(
        image: np.ndarray,
        stored_embedding: np.ndarray,
        similarity_threshold: float,
    ) -> Tuple[bool, float, bool, str]:
        """
        Single-pass verification: runs face detection/embedding extraction once,
        computes similarity against stored_embedding, and runs anti-spoof liveness checks.
        """
        face = FaceService._detect_largest_face(image)
        if face is None:
            return False, 0.0, False, "No face detected in scan frame"

        similarity = FaceService.compute_similarity(face.normed_embedding, stored_embedding)
        match = similarity >= similarity_threshold
        liveness_passed, liveness_detail = FaceService._evaluate_liveness(face, image)
        return match, round(similarity, 4), liveness_passed, liveness_detail

    @staticmethod
    def embedding_to_list(embedding: np.ndarray) -> List[float]:
        """Convert numpy embedding to Python float list."""
        return embedding.astype(float).tolist()

    @staticmethod
    def list_to_embedding(float_list: List[float]) -> np.ndarray:
        """Convert Python float list back to numpy array."""
        return np.array(float_list, dtype=np.float32)
