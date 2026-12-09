import logging
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError

from app.api.routes.auth import get_current_user
from app.database.session import engine
from app.models.user import User
from app.services.local_storage import local_storage

router = APIRouter()
logger = logging.getLogger(__name__)


class HealthResponse(BaseModel):
    status: Literal["ok"]
    database: Literal["ok"]
    storage: Literal["ok"]
    available_bytes: int


@router.get("/health", response_model=HealthResponse, tags=["health"])
def health_check(current_user: User = Depends(get_current_user)) -> HealthResponse:
    try:
        with engine.connect() as connection:
            connection.execute(text("SELECT 1"))
    except SQLAlchemyError as error:
        logger.exception("Database health probe failed.")
        raise HTTPException(
            status_code=503,
            detail="Service temporarily unavailable.",
        ) from error

    try:
        available_bytes = local_storage.available_bytes()
    except OSError as error:
        logger.exception("Storage health probe failed.")
        raise HTTPException(
            status_code=503,
            detail="Service temporarily unavailable.",
        ) from error

    return HealthResponse(
        status="ok",
        database="ok",
        storage="ok",
        available_bytes=available_bytes,
    )
