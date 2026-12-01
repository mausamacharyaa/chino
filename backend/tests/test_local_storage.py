from io import BytesIO
from pathlib import Path

import pytest

import app.services.local_storage as local_storage_module
from app.services.local_storage import LocalStorageService


def test_store_and_read_stream_with_generated_id(tmp_path: Path) -> None:
    storage = LocalStorageService(tmp_path / "media")
    content = b"media bytes" * 100

    stored = storage.store_stream(BytesIO(content))

    assert len(stored.storage_id) == 32
    assert stored.size_bytes == len(content)
    assert stored.storage_id not in {"original-name.jpg", "../outside"}
    with storage.open_read(stored.storage_id) as stored_file:
        assert stored_file.read() == content


def test_rejects_path_traversal_and_removes_partial_upload(tmp_path: Path) -> None:
    storage = LocalStorageService(tmp_path / "media")

    with pytest.raises(ValueError, match="Invalid storage ID"):
        storage.open_read("../outside")

    with pytest.raises(ValueError, match="configured storage limit"):
        storage.store_stream(BytesIO(b"too large"), max_bytes=2)

    assert list(storage.root.iterdir()) == []


def test_delete_removes_stored_object(tmp_path: Path) -> None:
    storage = LocalStorageService(tmp_path / "media")
    stored = storage.store_stream(BytesIO(b"content"))

    storage.delete(stored.storage_id)

    with pytest.raises(FileNotFoundError):
        storage.open_read(stored.storage_id)


def test_does_not_remove_existing_temp_file_on_id_collision(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    storage = LocalStorageService(tmp_path / "media")
    storage_id = "a" * 32
    temporary_path = storage.root / f".{storage_id}.part"
    temporary_path.write_bytes(b"keep this file")

    class FixedId:
        hex = storage_id

    monkeypatch.setattr(local_storage_module, "uuid4", lambda: FixedId())

    with pytest.raises(FileExistsError):
        storage.store_stream(BytesIO(b"new content"))

    assert temporary_path.read_bytes() == b"keep this file"
