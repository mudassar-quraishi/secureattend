"""Face verification API endpoints."""

import logging

from fastapi import APIRouter, File, HTTPException, UploadFile

from app.face.service import FaceService, MAX_IMAGE_BYTES
from app.models.schemas import EmbeddingResponse, FaceVerifyRequest, FaceVerifyResponse

logger = logging.getLogger(__name__)
router = APIRouter()


@router.post("/embed", response_model=EmbeddingResponse)
async def extract_embedding(face_frame: UploadFile = File(...)):
    """Extract a 512-d face embedding from an uploaded single-face image."""
    if not FaceService.is_loaded():
        raise HTTPException(status_code=503, detail="Face model not loaded")

    image_bytes = await face_frame.read(MAX_IMAGE_BYTES + 1)
    if len(image_bytes) > MAX_IMAGE_BYTES:
        raise HTTPException(status_code=413, detail="Image exceeds 5 MB maximum upload size")

    image = FaceService.decode_image(image_bytes)
    if image is None:
        raise HTTPException(status_code=400, detail="Could not decode image")

    embedding, error_detail = FaceService.extract_enrollment_embedding(image)
    if embedding is None:
        raise HTTPException(
            status_code=400,
            detail=error_detail or "No face detected in the image. Ensure a clear, well-lit face photo.",
        )

    logger.info("Embedding extracted successfully (dim: %d)", len(embedding))
    return EmbeddingResponse(embedding=FaceService.embedding_to_list(embedding))


@router.post("/verify", response_model=FaceVerifyResponse)
async def verify_face(request: FaceVerifyRequest):
    """Compare a face frame against a stored embedding and run anti-spoof liveness in one pass."""
    if not FaceService.is_loaded():
        raise HTTPException(status_code=503, detail="Face model not loaded")

    image = FaceService.decode_base64_image(request.face_frame_base64)
    if image is None:
        raise HTTPException(status_code=400, detail="Could not decode face frame image")

    stored_embedding = FaceService.list_to_embedding(request.stored_embedding)
    match, similarity, liveness_passed, liveness_detail = FaceService.verify_face_and_liveness(
        image=image,
        stored_embedding=stored_embedding,
        similarity_threshold=request.similarity_threshold,
    )

    logger.info(
        "Face verification: match=%s (sim=%.3f, threshold=%.2f), liveness=%s",
        match,
        similarity,
        request.similarity_threshold,
        liveness_passed,
    )

    return FaceVerifyResponse(
        match=match,
        similarity=similarity,
        liveness_passed=liveness_passed,
        liveness_detail=liveness_detail,
    )
