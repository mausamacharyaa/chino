import asyncio
from collections.abc import Iterator
from pathlib import Path

import httpx
import pytest
from sqlalchemy import create_engine, select
from sqlalchemy.orm import Session, sessionmaker

from app.api.routes import media
from app.database.base import Base
from app.database.session import get_db
from app.main import app
from app.models.media import MediaItem
from app.services.local_storage import LocalStorageService

_PNG = (
    b"\x89PNG\r\n\x1a\n"
    b"\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01"
    b"\x08\x06\x00\x00\x00\x1f\x15\xc4\x89"
    b"\x00\x00\x00\x0bIDAT\x08\xd7c\xf8\x0f\x00\x01\x01\x01\x00"
    b"\x18\xdd\x8d\xb4"
    b"\x00\x00\x00\x00IEND\xaeB`\x82"
)


@pytest.fixture
def media_client(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Iterator[LocalStorageService]:
    test_engine = create_engine(
        f"sqlite:///{(tmp_path / 'media-test.db').as_posix()}",
        connect_args={"check_same_thread": False},
    )
    Base.metadata.create_all(bind=test_engine)
    test_session = sessionmaker(bind=test_engine, autoflush=False, autocommit=False)

    def override_get_db() -> Iterator[Session]:
        database = test_session()
        try:
            yield database
        finally:
            database.close()

    storage = LocalStorageService(tmp_path / "storage")
    app.dependency_overrides[get_db] = override_get_db
    monkeypatch.setattr(media, "local_storage", storage)
    try:
        yield storage
    finally:
        app.dependency_overrides.clear()
        test_engine.dispose()


def _request(method: str, path: str, **kwargs: object) -> httpx.Response:
    async def send_request() -> httpx.Response:
        transport = httpx.ASGITransport(app=app)
        async with httpx.AsyncClient(
            transport=transport,
            base_url="http://testserver",
        ) as client:
            return await client.request(method, path, **kwargs)

    return asyncio.run(send_request())


def test_upload_persists_original_metadata_and_downloads_it(
    media_client: LocalStorageService,
) -> None:
    upload_response = _request(
        "POST",
        "/media/upload",
        files={"file": ("sample.png", _PNG, "image/png")},
    )

    assert upload_response.status_code == 201
    metadata = upload_response.json()
    media_id = metadata["id"]
    stored_path = media_client.root / media_id
    assert stored_path.is_file()
    assert stored_path.read_bytes() == _PNG
    assert metadata["filename"] == "sample.png"
    assert metadata["media_type"] == "image"
    assert metadata["content_type"] == "image/png"
    assert metadata["size_bytes"] == len(_PNG)

    database_engine = create_engine(f"sqlite:///{(media_client.root.parent / 'media-test.db').as_posix()}")
    try:
        with Session(database_engine) as database:
            row = database.scalar(select(MediaItem).where(MediaItem.id == media_id))
            assert row is not None
            assert row.filename == "sample.png"
            assert row.size_bytes == len(_PNG)
    finally:
        database_engine.dispose()

    list_response = _request("GET", "/media")
    assert list_response.status_code == 200
    assert [item["id"] for item in list_response.json()] == [media_id]

    download_response = _request("GET", f"/media/{media_id}/download")
    assert download_response.status_code == 200
    assert download_response.content == _PNG
    assert download_response.headers["content-type"] == "image/png"


def test_upload_rejects_unsupported_and_oversized_files(
    media_client: LocalStorageService,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    unsupported_response = _request(
        "POST",
        "/media/upload",
        files={"file": ("notes.txt", b"not media", "text/plain")},
    )
    assert unsupported_response.status_code == 415

    monkeypatch.setattr(media.settings, "max_upload_size_bytes", 16)
    oversized_response = _request(
        "POST",
        "/media/upload",
        files={"file": ("sample.png", _PNG, "image/png")},
    )
    assert oversized_response.status_code == 413
    assert list(media_client.root.iterdir()) == []
