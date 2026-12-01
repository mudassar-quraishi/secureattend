"""Internal API key verification dependency for ML endpoints."""

import hmac
import os
from fastapi import Header, HTTPException, status


DEV_DEFAULT_KEY = "dev-internal-ml-key-change-in-prod"


def validate_startup_security() -> None:
    """Fail fast in production if internal ML API key is missing or left at dev default."""
    if os.getenv("ML_ENV", "development").lower() == "production":
        api_key = os.getenv("ML_INTERNAL_API_KEY", "").strip()
        if not api_key or api_key == DEV_DEFAULT_KEY or len(api_key) < 16:
            raise RuntimeError(
                "ML_INTERNAL_API_KEY must be set to a strong secret (>=16 chars) when ML_ENV=production"
            )


async def verify_internal_api_key(
    x_internal_api_key: str | None = Header(default=None, alias="X-Internal-API-Key"),
) -> None:
    """
    Validate shared secret from the backend service.
    In non-production environments with no ML_INTERNAL_API_KEY configured, allows local/test calls.
    """
    expected_key = os.getenv("ML_INTERNAL_API_KEY", "").strip()
    is_prod = os.getenv("ML_ENV", "development").lower() == "production"

    if not expected_key:
        if is_prod:
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Internal ML API key is not configured",
            )
        return

    if not x_internal_api_key or not hmac.compare_digest(x_internal_api_key, expected_key):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or missing internal API key",
        )
