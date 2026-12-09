import asyncio
from collections.abc import Iterator
from pathlib import Path

import httpx
import pytest
from sqlalchemy import create_engine, inspect, select
from sqlalchemy.orm import Session, sessionmaker
from pwdlib import PasswordHash

from app.api.routes import media
from app.bootstrap_users import provision_second_account, provision_two_accounts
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
_TEST_PASSWORD = "a-strong-password-123"
_TEST_USERS = (
    ("owner@example.com", "a" * 32),
    ("second@example.com", "b" * 32),
)
_TEST_PASSWORD_HASH = PasswordHash.recommended().hash(_TEST_PASSWORD)


@pytest.fixture
def media_client(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Iterator[LocalStorageService]:
    test_engine = create_engine(
        f"sqlite:///{(tmp_path / 'media-test.db').as_posix()}",
        connect_args={"check_same_thread": False},
    )
    Base.metadata.create_all(bind=test_engine)
    test_session = sessionmaker(bind=test_engine, autoflush=False, autocommit=False)
    with test_session() as database:
        database.add_all(
            [
                User(id=user_id, email=email, password_hash=_TEST_PASSWORD_HASH)
                for email, user_id in _TEST_USERS
            ]
        )
        database.commit()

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


def _login_user(email: str) -> dict[str, str]:
    response = _request(
        "POST", "/auth/login", json={"email": email, "password": _TEST_PASSWORD}
    )
    assert response.status_code == 200, response.text
    return {"Authorization": f"Bearer {response.json()['access_token']}"}


def test_upload_persists_original_metadata_and_downloads_it(
    media_client: LocalStorageService,
) -> None:
    assert _request("GET", "/media").status_code == 401
    headers = _login_user("owner@example.com")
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
            assert row.owner_id is None
            owner = _request("GET", "/auth/me", headers=headers).json()
            assert row.uploader_id == owner["id"]
            assert metadata["uploader_email"] == owner["email"]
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
    headers = _login_user("owner@example.com")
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


def test_media_is_shared_and_either_account_can_delete_it(
    media_client: LocalStorageService,
) -> None:
    owner_headers = _login_user("owner@example.com")
    upload_response = _request(
        "POST",
        "/media/upload",
        files={"file": ("private.png", _PNG, "image/png")},
        headers=owner_headers,
    )
    assert upload_response.status_code == 201
    media_id = upload_response.json()["id"]
    stored_path = media_client.root / media_id

    other_headers = _login_user("second@example.com")
    assert [
        item["id"] for item in _request("GET", "/media", headers=other_headers).json()
    ] == [media_id]
    assert _request(
        "GET",
        f"/media/{media_id}/download",
        headers=other_headers,
    ).content == _PNG
    assert stored_path.is_file()

    delete_response = _request(
        "DELETE",
        f"/media/{media_id}",
        headers=other_headers,
    )
    assert delete_response.status_code == 204
    assert not stored_path.exists()
    assert _request("GET", "/media", headers=owner_headers).json() == []


def test_authentication_migrates_existing_media_without_losing_metadata(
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
    assert "uploader_id" in columns
    with legacy_engine.connect() as connection:
        assert connection.exec_driver_sql("SELECT COUNT(*) FROM media").scalar_one() == 1
    legacy_engine.dispose()


def test_registration_login_and_me_endpoints(media_client: LocalStorageService) -> None:
    headers = _login_user("owner@example.com")
    account = _request("GET", "/auth/me", headers=headers)
    assert account.status_code == 200
    assert account.json()["email"] == "owner@example.com"

    assert _request("POST", "/auth/register", json={}).status_code == 404
    assert _request("GET", "/health").status_code == 401
    assert _request("GET", "/health", headers=headers).status_code == 200
    assert _request("GET", "/docs").status_code == 404
    assert _request("GET", "/openapi.json").status_code == 404

    invalid_login = _request(
        "POST",
        "/auth/login",
        json={"email": "owner@example.com", "password": "wrong-password"},
    )
    assert invalid_login.status_code == 401

    login = _request(
        "POST",
        "/auth/login",
        json={"email": "owner@example.com", "password": _TEST_PASSWORD},
    )
    assert login.status_code == 200
    assert login.json()["token_type"] == "bearer"

    third_account = _request(
        "POST",
        "/auth/register",
        json={"email": "account@example.com", "password": "a-strong-password-123"},
    )
    assert third_account.status_code == 404


def test_bootstrap_creates_only_two_hashed_accounts_and_attributes_legacy_media(
    tmp_path: Path,
) -> None:
    test_engine = create_engine(
        f"sqlite:///{(tmp_path / 'bootstrap.db').as_posix()}",
        connect_args={"check_same_thread": False},
    )
    Base.metadata.create_all(bind=test_engine)
    test_session = sessionmaker(bind=test_engine, autoflush=False, autocommit=False)
    legacy_id = "c" * 32
    with test_session() as database:
        database.add(
            MediaItem(
                id=legacy_id,
                filename="legacy.png",
                media_type="image",
                content_type="image/png",
                size_bytes=len(_PNG),
            )
        )
        database.commit()
        first_user, second_user = provision_two_accounts(
            database,
            "first@example.com",
            _TEST_PASSWORD,
            "second@example.com",
            _TEST_PASSWORD,
        )
        assert first_user.password_hash != _TEST_PASSWORD
        assert PasswordHash.recommended().verify(
            _TEST_PASSWORD,
            first_user.password_hash,
        )
        assert database.scalar(select(MediaItem).where(MediaItem.id == legacy_id)).uploader_id == second_user.id
        assert len(list(database.scalars(select(User)))) == 2
        with pytest.raises(RuntimeError, match="empty users table"):
            provision_two_accounts(
                database,
                "third@example.com",
                _TEST_PASSWORD,
                "fourth@example.com",
                _TEST_PASSWORD,
            )
    test_engine.dispose()


def test_bootstrap_adds_second_account_without_replacing_the_existing_user(
    tmp_path: Path,
) -> None:
    test_engine = create_engine(
        f"sqlite:///{(tmp_path / 'existing-account.db').as_posix()}",
        connect_args={"check_same_thread": False},
    )
    Base.metadata.create_all(bind=test_engine)
    test_session = sessionmaker(bind=test_engine, autoflush=False, autocommit=False)
    with test_session() as database:
        existing_user = User(
            id="d" * 32,
            email="existing@example.com",
            password_hash="existing-argon-hash",
        )
        legacy_media = MediaItem(
            id="e" * 32,
            filename="legacy.png",
            media_type="image",
            content_type="image/png",
            size_bytes=len(_PNG),
        )
        database.add_all((existing_user, legacy_media))
        database.commit()

        second_user = provision_second_account(
            database,
            "second@example.com",
            _TEST_PASSWORD,
        )

        users = list(database.scalars(select(User).order_by(User.email)))
        assert [(user.id, user.email) for user in users] == [
            ("d" * 32, "existing@example.com"),
            (second_user.id, "second@example.com"),
        ]
        assert users[0].password_hash == "existing-argon-hash"
        assert legacy_media.uploader_id == second_user.id
        with pytest.raises(RuntimeError, match="exactly one existing account"):
            provision_second_account(
                database,
                "third@example.com",
                _TEST_PASSWORD,
            )
    test_engine.dispose()


def test_shared_albums_can_be_created_renamed_and_reordered(
    media_client: LocalStorageService,
) -> None:
    first_headers = _login_user("owner@example.com")
    second_headers = _login_user("second@example.com")
    assert _request("GET", "/albums").status_code == 401

    album_response = _request(
        "POST",
        "/albums",
        json={"name": "  Weekend  "},
        headers=first_headers,
    )
    assert album_response.status_code == 201
    album = album_response.json()
    assert album["name"] == "Weekend"
    assert album["media_count"] == 0

    uploaded_ids = []
    for filename in ("first.png", "second.png"):
        response = _request(
            "POST",
            "/media/upload",
            files={"file": (filename, _PNG, "image/png")},
            headers=first_headers,
        )
        assert response.status_code == 201
        uploaded_ids.append(response.json()["id"])

    for media_id in uploaded_ids:
        added = _request(
            "PUT",
            f"/albums/{album['id']}/media/{media_id}",
            headers=first_headers,
        )
        assert added.status_code == 204

    reorder = _request(
        "PUT",
        f"/albums/{album['id']}/order",
        json={"media_ids": uploaded_ids[::-1]},
        headers=second_headers,
    )
    assert reorder.status_code == 204
    assert _request(
        "PUT",
        f"/albums/{album['id']}/order",
        json={"media_ids": uploaded_ids[:1]},
        headers=second_headers,
    ).status_code == 422

    media_response = _request(
        "GET",
        f"/albums/{album['id']}/media",
        headers=second_headers,
    )
    assert [item["id"] for item in media_response.json()] == uploaded_ids[::-1]
    assert all(item["uploader_email"] == "owner@example.com" for item in media_response.json())

    renamed = _request(
        "PATCH",
        f"/albums/{album['id']}",
        json={"name": "Trip"},
        headers=second_headers,
    )
    assert renamed.status_code == 200
    assert renamed.json()["name"] == "Trip"
    assert renamed.json()["media_count"] == 2


def test_video_stream_supports_authenticated_byte_ranges(
    media_client: LocalStorageService,
) -> None:
    headers = _login_user("owner@example.com")
    video_bytes = b"\x00\x00\x00\x18ftypisom0123456789"
    uploaded = _request(
        "POST",
        "/media/upload",
        files={"file": ("sample.mp4", video_bytes, "video/mp4")},
        headers=headers,
    )
    assert uploaded.status_code == 201
    media_id = uploaded.json()["id"]

    assert _request("GET", f"/media/{media_id}/stream").status_code == 401
    partial = _request(
        "GET",
        f"/media/{media_id}/stream",
        headers={**headers, "Range": "bytes=4-11"},
    )
    assert partial.status_code == 206
    assert partial.content == video_bytes[4:12]
    assert partial.headers["content-range"] == f"bytes 4-11/{len(video_bytes)}"
    assert partial.headers["accept-ranges"] == "bytes"
    preflight = _request(
        "OPTIONS",
        f"/media/{media_id}/stream",
        headers={
            "Origin": "http://localhost:5000",
            "Access-Control-Request-Method": "GET",
            "Access-Control-Request-Headers": "authorization,range",
        },
    )
    assert preflight.status_code == 200
    assert "range" in preflight.headers["access-control-allow-headers"].lower()

    invalid_range = _request(
        "GET",
        f"/media/{media_id}/stream",
        headers={**headers, "Range": "bytes=999-"},
    )
    assert invalid_range.status_code == 416
