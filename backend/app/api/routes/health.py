from typing import Literal

from fastapi import APIRouter
from pydantic import BaseModel
from sqlalchemy import text

from app.database.session import engine
from app.services.local_storage import local_storage

router = APIRouter()


class HealthResponse(BaseModel):
    status: Literal["ok"]
    database: Literal["ok"]
    storage: Literal["ok"]
    available_bytes: int


@router.get("/health", response_model=HealthResponse, tags=["health"])
def health_check() -> HealthResponse:
    with engine.connect() as connection:
        connection.execute(text("SELECT 1"))

    return HealthResponse(
        status="ok",
        database="ok",
        storage="ok",
        available_bytes=local_storage.available_bytes(),
    )
