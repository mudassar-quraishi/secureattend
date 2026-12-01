"""
SecureAttend ML Microservice

Provides face embedding extraction, face verification + liveness detection,
and stateless behavioral anomaly scoring endpoints.
"""

import logging
import os
from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.anomaly.router import router as anomaly_router
from app.face.router import router as face_router
from app.face.service import FaceService
from app.security import validate_startup_security, verify_internal_api_key

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
)
logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Validate security configuration and load ML models on startup."""
    validate_startup_security()
    logger.info("Loading face analysis model (buffalo_s)...")
    FaceService.initialize()
    if FaceService.is_loaded():
        logger.info("Face analysis model loaded successfully")
    else:
        logger.warning("ML service started in degraded mode — face model failed to load")
    yield
    logger.info("ML service shutting down")


app = FastAPI(
    title="SecureAttend ML Service",
    description="Face verification, liveness detection, and anomaly scoring",
    version="1.0.0",
    lifespan=lifespan,
    docs_url=None if os.getenv("ML_ENV", "development").lower() == "production" else "/docs",
    redoc_url=None if os.getenv("ML_ENV", "development").lower() == "production" else "/redoc",
)

cors_origins = [
    origin.strip()
    for origin in os.getenv("ML_CORS_ORIGINS", "").split(",")
    if origin.strip()
]
if cors_origins:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=cors_origins,
        allow_methods=["GET", "POST"],
        allow_headers=["Content-Type", "X-Internal-API-Key"],
    )

app.include_router(
    face_router,
    prefix="/api/face",
    tags=["Face Verification"],
    dependencies=[Depends(verify_internal_api_key)],
)
app.include_router(
    anomaly_router,
    prefix="/api/anomaly",
    tags=["Anomaly Detection"],
    dependencies=[Depends(verify_internal_api_key)],
)


@app.get("/health")
async def health():
    loaded = FaceService.is_loaded()
    liveness_loaded = FaceService.is_liveness_model_loaded()
    status_code = 200 if loaded else 503
    return JSONResponse(
        status_code=status_code,
        content={
            "status": "healthy" if loaded else "unhealthy",
            "model_loaded": loaded,
            "liveness_model_loaded": liveness_loaded,
        },
    )
