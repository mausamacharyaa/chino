from contextlib import asynccontextmanager
from collections.abc import AsyncIterator

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import Engine, inspect, text

from app.api.routes.auth import router as auth_router
from app.api.routes.health import router as health_router
from app.api.routes.albums import router as albums_router
from app.api.routes.media import router as media_router
from app.database.base import Base
from app.database.session import engine
from app.models import MediaItem, User  # noqa: F401


def initialize_database(database_engine: Engine = engine) -> None:
    Base.metadata.create_all(bind=database_engine)
    if "owner_id" not in {
        column["name"] for column in inspect(database_engine).get_columns("media")
    }:
        with database_engine.begin() as connection:
            connection.execute(
                text("ALTER TABLE media ADD COLUMN owner_id VARCHAR(32) REFERENCES users(id)")
            )
    if "uploader_id" not in {
        column["name"] for column in inspect(database_engine).get_columns("media")
    }:
        with database_engine.begin() as connection:
            connection.execute(
                text("ALTER TABLE media ADD COLUMN uploader_id VARCHAR(32) REFERENCES users(id)")
            )
    with database_engine.begin() as connection:
        connection.execute(
            text("CREATE INDEX IF NOT EXISTS ix_media_owner_id ON media (owner_id)")
        )
        connection.execute(
            text(
                "CREATE INDEX IF NOT EXISTS ix_media_uploader_id ON media (uploader_id)"
            )
        )


@asynccontextmanager
async def lifespan(_: FastAPI) -> AsyncIterator[None]:
    initialize_database()
    yield


app = FastAPI(
    title="TogetherCloud API",
    version="0.1.0",
    lifespan=lifespan,
    docs_url=None,
    redoc_url=None,
    openapi_url=None,
)
app.add_middleware(
    CORSMiddleware,
    allow_origins=[
        "http://localhost:5000",
        "http://127.0.0.1:5000",
    ],
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE"],
    allow_headers=["Accept", "Authorization", "Content-Type", "Range"],
    expose_headers=["Accept-Ranges", "Content-Range"],
)
app.include_router(auth_router)
app.include_router(health_router)
app.include_router(media_router)
app.include_router(albums_router)
