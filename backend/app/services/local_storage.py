import re
import shutil
from dataclasses import dataclass
from pathlib import Path
from typing import BinaryIO
from uuid import uuid4

from app.core.config import settings

_STORAGE_ID_PATTERN = re.compile(r"^[0-9a-f]{32}$")
_CHUNK_SIZE = 1024 * 1024


@dataclass(frozen=True)
class StoredObject:
    storage_id: str
    size_bytes: int


@dataclass(frozen=True)
class StagedDeletion:
    storage_id: str
    temporary_path: Path


class LocalStorageService:
    def __init__(self, root: Path) -> None:
        self.root = root.expanduser().resolve()
        self.root.mkdir(parents=True, exist_ok=True)

    def store_stream(
        self,
        source: BinaryIO,
        *,
        max_bytes: int | None = None,
    ) -> StoredObject:
        storage_id = uuid4().hex
        temporary_path = self.root / f".{storage_id}.part"
        destination = self._path_for_id(storage_id)
        size_bytes = 0
        temporary_created = False

        try:
            with temporary_path.open("xb") as destination_file:
                temporary_created = True
                while True:
                    chunk = source.read(_CHUNK_SIZE)
                    if not chunk:
                        break
                    if not isinstance(chunk, bytes):
                        raise TypeError("Source stream must return bytes.")

                    size_bytes += len(chunk)
                    if max_bytes is not None and size_bytes > max_bytes:
                        raise ValueError("File exceeds the configured storage limit.")
                    destination_file.write(chunk)

            if destination.exists():
                raise FileExistsError("Generated storage ID already exists.")
            temporary_path.replace(destination)
        except Exception:
            if temporary_created:
                temporary_path.unlink(missing_ok=True)
            raise

        return StoredObject(storage_id=storage_id, size_bytes=size_bytes)

    def open_read(self, storage_id: str) -> BinaryIO:
        path = self._path_for_id(storage_id)
        if path.is_symlink():
            raise ValueError("Storage object must not be a symbolic link.")

        resolved_path = path.resolve(strict=True)
        if resolved_path.parent != self.root or not resolved_path.is_file():
            raise FileNotFoundError("Storage object was not found.")
        return resolved_path.open("rb")

    def delete(self, storage_id: str) -> None:
        path = self._path_for_id(storage_id)
        if path.is_symlink():
            raise ValueError("Storage object must not be a symbolic link.")
        path.unlink()

    def stage_delete(self, storage_id: str) -> StagedDeletion:
        path = self._path_for_id(storage_id)
        if path.is_symlink():
            raise ValueError("Storage object must not be a symbolic link.")

        resolved_path = path.resolve(strict=True)
        if resolved_path.parent != self.root or not resolved_path.is_file():
            raise FileNotFoundError("Storage object was not found.")

        temporary_path = self.root / f".{storage_id}.{uuid4().hex}.deleting"
        resolved_path.replace(temporary_path)
        return StagedDeletion(storage_id=storage_id, temporary_path=temporary_path)

    def restore_delete(self, staged: StagedDeletion) -> None:
        destination = self._path_for_id(staged.storage_id)
        if destination.exists():
            raise FileExistsError("Storage object already exists.")
        staged.temporary_path.replace(destination)

    def finalize_delete(self, staged: StagedDeletion) -> None:
        staged.temporary_path.unlink()

    def available_bytes(self) -> int:
        return shutil.disk_usage(self.root).free

    def _path_for_id(self, storage_id: str) -> Path:
        if not _STORAGE_ID_PATTERN.fullmatch(storage_id):
            raise ValueError("Invalid storage ID.")
        return self.root / storage_id


local_storage = LocalStorageService(settings.resolve_backend_path(settings.storage_path))
