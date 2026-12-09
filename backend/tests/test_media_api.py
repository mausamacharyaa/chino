import asyncio
from collections.abc import Iterator
from pathlib import Path

import httpx
import pytest
from sqlalchemy import create_engine, inspect, select
from sqlalchemy.orm import Session, sessionmaker

from app.api.routes import media
from app.database.base import Base
from app.database.session import get_db
from app.main import app, initialize_database
from app.models.media import MediaItem
from app.models.user import User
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


def _register_user(email: str) -> dict[str, str]:
    response = _request(
        "POST",
        "/auth/register",
        json={"email": email, "password": "a-strong-password-123"},
    )
    assert response.status_code == 201, response.text
    return {"Authorization": f"Bearer {response.json()['access_token']}"}


def test_upload_persists_original_metadata_and_downloads_it(
    media_client: LocalStorageService,
) -> None:
    assert _request("GET", "/media").status_code == 401
    headers = _register_user("owner@example.com")
    upload_response = _request(
        "POST",
        "/media/upload",
        files={"file": ("sample.png", _PNG, "image/png")},
        headers=headers,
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
            owner = _request("GET", "/auth/me", headers=headers).json()
            assert row.owner_id == owner["id"]
    finally:
        database_engine.dispose()

    list_response = _request("GET", "/media", headers=headers)
    assert list_response.status_code == 200
    assert [item["id"] for item in list_response.json()] == [media_id]

    download_response = _request("GET", f"/media/{media_id}/download", headers=headers)
    assert download_response.status_code == 200
    assert download_response.content == _PNG
    assert download_response.headers["content-type"] == "image/png"


def test_upload_rejects_unsupported_and_oversized_files(
    media_client: LocalStorageService,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    headers = _register_user("limits@example.com")
    unsupported_response = _request(
        "POST",
        "/media/upload",
        files={"file": ("notes.txt", b"not media", "text/plain")},
        headers=headers,
    )
    assert unsupported_response.status_code == 415

    monkeypatch.setattr(media.settings, "max_upload_size_bytes", 16)
    oversized_response = _request(
        "POST",
        "/media/upload",
        files={"file": ("sample.png", _PNG, "image/png")},
        headers=headers,
    )
    assert oversized_response.status_code == 413
    assert list(media_client.root.iterdir()) == []


def test_media_is_private_and_delete_removes_metadata_and_original_file(
    media_client: LocalStorageService,
) -> None:
    owner_headers = _register_user("first@example.com")
    upload_response = _request(
        "POST",
        "/media/upload",
        files={"file": ("private.png", _PNG, "image/png")},
        headers=owner_headers,
    )
    assert upload_response.status_code == 201
    media_id = upload_response.json()["id"]
    stored_path = media_client.root / media_id

    other_headers = _register_user("second@example.com")
    assert _request("GET", "/media", headers=other_headers).json() == []
    assert _request(
        "GET",
        f"/media/{media_id}/download",
        headers=other_headers,
    ).status_code == 404
    assert _request(
        "DELETE",
        f"/media/{media_id}",
        headers=other_headers,
    ).status_code == 404
    assert stored_path.is_file()

    delete_response = _request(
        "DELETE",
        f"/media/{media_id}",
        headers=owner_headers,
    )
    assert delete_response.status_code == 204
    assert not stored_path.exists()
    assert _request("GET", "/media", headers=owner_headers).json() == []


def test_authentication_validates_credentials_and_migrates_existing_media(
    tmp_path: Path,
) -> None:
    legacy_engine = create_engine(
        f"sqlite:///{(tmp_path / 'legacy.db').as_posix()}",
        connect_args={"check_same_thread": False},
    )
    with legacy_engine.begin() as connection:
        connection.exec_driver_sql(
            "CREATE TABLE media (id VARCHAR(32) PRIMARY KEY, filename VARCHAR(255) NOT NULL, "
            "media_type VARCHAR(10) NOT NULL, content_type VARCHAR(100) NOT NULL, "
            "size_bytes INTEGER NOT NULL, created_at DATETIME NOT NULL)"
        )
        connection.exec_driver_sql(
            "INSERT INTO media (id, filename, media_type, content_type, size_bytes, created_at) "
            "VALUES ('a' || printf('%031d', 1), 'legacy.png', 'image', 'image/png', 8, "
            "'2026-01-01 00:00:00')"
        )

    initialize_database(legacy_engine)

    columns = {column["name"] for column in inspect(legacy_engine).get_columns("media")}
    assert "owner_id" in columns
    with legacy_engine.connect() as connection:
        assert connection.exec_driver_sql("SELECT COUNT(*) FROM media").scalar_one() == 1
    legacy_engine.dispose()


def test_registration_login_and_me_endpoints(media_client: LocalStorageService) -> None:
    headers = _register_user("account@example.com")
    account = _request("GET", "/auth/me", headers=headers)
    assert account.status_code == 200
    assert account.json()["email"] == "account@example.com"

    invalid_login = _request(
        "POST",
        "/auth/login",
        json={"email": "account@example.com", "password": "wrong-password"},
    )
    assert invalid_login.status_code == 401

    login = _request(
        "POST",
        "/auth/login",
        json={"email": "account@example.com", "password": "a-strong-password-123"},
    )
    assert login.status_code == 200
    assert login.json()["token_type"] == "bearer"

    duplicate = _request(
        "POST",
        "/auth/register",
        json={"email": "account@example.com", "password": "a-strong-password-123"},
    )
    assert duplicate.status_code == 409
