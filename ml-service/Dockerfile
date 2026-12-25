FROM python:3.11-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    ML_ENV=production \
    INSIGHTFACE_HOME=/app/.insightface \
    LIVENESS_MODEL_PATH=/app/.insightface/minifasnet_v2.onnx \
    PORT=8000

WORKDIR /app

# Install system dependencies for OpenCV, C++ build tools for insightface, & curl for healthcheck
RUN apt-get update && apt-get install -y --no-install-recommends \
    libglib2.0-0 libsm6 libxext6 libxrender-dev libgomp1 curl build-essential \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip install --no-cache-dir setuptools wheel cython "numpy==1.26.4" \
    && pip install --no-cache-dir --no-build-isolation -r requirements.txt

# Pre-bake InsightFace buffalo_s weights and MiniFASNetV2 anti-spoof ONNX model into image
RUN mkdir -p /app/.insightface && python -c "\
from insightface.app import FaceAnalysis; \
app = FaceAnalysis(name='buffalo_s', root='/app/.insightface', providers=['CPUExecutionProvider']); \
app.prepare(ctx_id=-1, det_size=(640, 640))" \
    && curl -fsSL "https://huggingface.co/garciafido/minifasnet-v2-anti-spoofing-onnx/resolve/main/minifasnet_v2.onnx" \
       -o /app/.insightface/minifasnet_v2.onnx

COPY app/ ./app/

# Run as non-root user
RUN useradd --create-home --shell /bin/bash appuser && chown -R appuser:appuser /app
USER appuser

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
    CMD curl -f http://localhost:${PORT}/health || exit 1

CMD ["sh", "-c", "uvicorn app.main:app --host 0.0.0.0 --port ${PORT}"]
