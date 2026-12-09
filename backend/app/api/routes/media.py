import logging
from collections.abc import Iterator
from pathlib import PurePosixPath
from typing import BinaryIO
from urllib.parse import quote

from fastapi import APIRouter, Depends, File, HTTPException, Query, Request, Response, UploadFile, status
from fastapi.responses import StreamingResponse
from sqlalchemy import delete, select
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session, selectinload

from app.core.config import settings
from app.api.routes.auth import get_current_user
from app.database.session import get_db
from app.models.album import AlbumMedia
from app.models.media import MediaItem
from app.models.user import User
from app.schemas.media import MediaResponse
from app.services.local_storage import local_storage

router = APIRouter(prefix="/media", tags=["media"])
logger = logging.getLogger(__name__)

_SUPPORTED_FILES = {
    ".jpg": ("image", "image/jpeg"),
    ".jpeg": ("image", "image/jpeg"),
    ".png": ("image", "image/png"),
    ".gif": ("image", "image/gif"),
    ".webp": ("image", "image/webp"),
    ".bmp": ("image", "image/bmp"),
    ".mp4": ("video", "video/mp4"),
    ".m4v": ("video", "video/x-m4v"),
    ".mov": ("video", "video/quicktime"),
    ".webm": ("video", "video/webm"),
    ".avi": ("video", "video/x-msvideo"),
    ".3gp": ("video", "video/3gpp"),
}
_CHUNK_SIZE = 64 * 1024


@router.post("/upload", response_model=MediaResponse, status_code=201)
def upload_media(
    file: UploadFile = File(...),
    database: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> MediaItem:
    filename = _safe_filename(file.filename)
    extension = PurePosixPath(filename).suffix.lower()
    media_details = _SUPPORTED_FILES.get(extension)
    if media_details is None:
        raise HTTPException(status_code=415, detail="Only supported image and video files can be uploaded.")

    media_type, expected_content_type = media_details
    declared_content_type = (file.content_type or "").split(";", maxsplit=1)[0].lower()
    if declared_content_type not in {"", "application/octet-stream", expected_content_type}:
        raise HTTPException(status_code=415, detail="The file extension and content type do not match.")

    try:
        signature = file.file.read(16)
        file.file.seek(0)
    except OSError as error:
        logger.exception("Could not inspect uploaded file.")
        raise HTTPException(status_code=400, detail="The uploaded file could not be read.") from error
    if not _has_valid_signature(extension, signature):
        raise HTTPException(status_code=415, detail="The uploaded file content is not a supported image or video.")

    try:
        stored = local_storage.store_stream(
            file.file,
            max_bytes=settings.max_upload_size_bytes,
        )
    except ValueError as error:
        raise HTTPException(status_code=413, detail="The uploaded file exceeds the maximum allowed size.") from error
    except OSError as error:
        logger.exception("Could not store uploaded media.")
        raise HTTPException(status_code=500, detail="The file could not be saved to local storage.") from error
    finally:
        file.file.close()

    if stored.size_bytes == 0:
        local_storage.delete(stored.storage_id)
        raise HTTPException(status_code=400, detail="The uploaded file is empty.")

    item = MediaItem(
        id=stored.storage_id,
        filename=filename,
        media_type=media_type,
        content_type=expected_content_type,
        size_bytes=stored.size_bytes,
        uploader_id=current_user.id,
        uploader=current_user,
    )
    try:
        database.add(item)
        database.commit()
        database.refresh(item)
    except SQLAlchemyError as error:
        database.rollback()
        try:
            local_storage.delete(stored.storage_id)
        except OSError:
            logger.exception("Could not remove media after its metadata could not be saved.")
        logger.exception("Could not save uploaded media metadata.")
        raise HTTPException(status_code=500, detail="The file metadata could not be saved.") from error
    return item


@router.get("", response_model=list[MediaResponse])
def list_media(
    limit: int = Query(default=30, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    database: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> list[MediaItem]:
    statement = (
        select(MediaItem)
        .options(selectinload(MediaItem.uploader))
        .order_by(MediaItem.created_at.desc(), MediaItem.id)
        .offset(offset)
        .limit(limit)
    )
    return list(database.scalars(statement))


@router.get("/{media_id}/download")
def download_media(
    media_id: str,
    database: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> StreamingResponse:
    item = database.scalar(
        select(MediaItem).where(
            MediaItem.id == media_id,
        )
    )
    if item is None:
        raise HTTPException(status_code=404, detail="Media not found.")

    try:
        media_file = local_storage.open_read(item.id)
    except (FileNotFoundError, ValueError) as error:
        logger.exception("Stored media is missing or invalid.")
        raise HTTPException(status_code=404, detail="Media not found.") from error

    filename = quote(item.filename, safe="")
    return StreamingResponse(
        _read_chunks(media_file),
        media_type=item.content_type,
        headers={"Content-Disposition": f"attachment; filename*=UTF-8''{filename}"},
    )


@router.get("/{media_id}/stream")
def stream_media(
    media_id: str,
    request: Request,
    database: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Response:
    item = database.get(MediaItem, media_id)
    if item is None:
        raise HTTPException(status_code=404, detail="Media not found.")
    if item.media_type != "video":
        raise HTTPException(status_code=415, detail="Only videos can be streamed.")

    try:
        media_file = local_storage.open_read(item.id)
    except (FileNotFoundError, ValueError) as error:
        logger.exception("Stored media is missing or invalid.")
        raise HTTPException(status_code=404, detail="Media not found.") from error

    file_size = item.size_bytes
    range_header = request.headers.get("range")
    headers = {
        "Accept-Ranges": "bytes",
        "Content-Disposition": f"inline; filename*=UTF-8''{quote(item.filename, safe='')}",
        "X-Content-Type-Options": "nosniff",
    }
    if range_header is None:
        headers["Content-Length"] = str(file_size)
        return StreamingResponse(
            _read_byte_range(media_file, 0, file_size),
            media_type=item.content_type,
            headers=headers,
        )

    try:
        start, end = _parse_range_header(range_header, file_size)
    except ValueError:
        media_file.close()
        return Response(
            status_code=416,
            headers={
                "Accept-Ranges": "bytes",
                "Content-Range": f"bytes */{file_size}",
            },
        )

    length = end - start + 1
    headers["Content-Length"] = str(length)
    headers["Content-Range"] = f"bytes {start}-{end}/{file_size}"
    return StreamingResponse(
        _read_byte_range(media_file, start, length),
        status_code=206,
        media_type=item.content_type,
        headers=headers,
    )


@router.delete("/{media_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_media(
    media_id: str,
    database: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Response:
    item = database.scalar(
        select(MediaItem).where(
            MediaItem.id == media_id,
        )
    )
    if item is None:
        raise HTTPException(status_code=404, detail="Media not found.")

    try:
        staged = local_storage.stage_delete(item.id)
    except (FileNotFoundError, ValueError) as error:
        logger.exception("Stored media is missing or invalid.")
        raise HTTPException(status_code=404, detail="Media not found.") from error
    except OSError as error:
        logger.exception("Could not stage local media deletion.")
        raise HTTPException(status_code=500, detail="The file could not be deleted.") from error

    try:
        database.execute(
            delete(AlbumMedia).where(AlbumMedia.media_id == item.id)
        )
        database.delete(item)
        database.commit()
    except SQLAlchemyError as error:
        database.rollback()
        try:
            local_storage.restore_delete(staged)
        except OSError:
            logger.exception("Could not restore a media file after delete rollback.")
        logger.exception("Could not delete media metadata.")
        raise HTTPException(status_code=500, detail="The media could not be deleted.") from error

    try:
        local_storage.finalize_delete(staged)
    except OSError as error:
        logger.exception("Could not remove staged media file after metadata deletion.")
        raise HTTPException(
            status_code=500,
            detail="Media metadata was deleted, but local file cleanup failed.",
        ) from error
    return Response(status_code=status.HTTP_204_NO_CONTENT)


def _safe_filename(filename: str | None) -> str:
    candidate = (filename or "").replace("\\", "/").rsplit("/", maxsplit=1)[-1].strip()
    if not candidate or len(candidate) > 255:
        raise HTTPException(status_code=400, detail="A valid filename is required.")
    return candidate


def _has_valid_signature(extension: str, signature: bytes) -> bool:
    if extension in {".jpg", ".jpeg"}:
        return signature.startswith(b"\xff\xd8\xff")
    if extension == ".png":
        return signature.startswith(b"\x89PNG\r\n\x1a\n")
    if extension == ".gif":
        return signature.startswith((b"GIF87a", b"GIF89a"))
    if extension == ".webp":
        return len(signature) >= 12 and signature[:4] == b"RIFF" and signature[8:12] == b"WEBP"
    if extension == ".bmp":
        return signature.startswith(b"BM")
    if extension in {".mp4", ".m4v", ".mov", ".3gp"}:
        return len(signature) >= 8 and signature[4:8] == b"ftyp"
    if extension == ".webm":
        return signature.startswith(b"\x1a\x45\xdf\xa3")
    if extension == ".avi":
        return len(signature) >= 12 and signature[:4] == b"RIFF" and signature[8:12] == b"AVI "
    return False


def _read_chunks(media_file: BinaryIO) -> Iterator[bytes]:
    try:
        while chunk := media_file.read(_CHUNK_SIZE):
            yield chunk
    finally:
        media_file.close()


def _read_byte_range(media_file: BinaryIO, start: int, length: int) -> Iterator[bytes]:
    try:
        media_file.seek(start)
        remaining = length
        while remaining:
            chunk = media_file.read(min(_CHUNK_SIZE, remaining))
            if not chunk:
                break
            remaining -= len(chunk)
            yield chunk
    finally:
        media_file.close()


def _parse_range_header(range_header: str, file_size: int) -> tuple[int, int]:
    if not range_header.startswith("bytes=") or "," in range_header or file_size <= 0:
        raise ValueError("Invalid byte range.")

    start_text, separator, end_text = range_header[6:].partition("-")
    if not separator:
        raise ValueError("Invalid byte range.")
    try:
        if start_text:
            start = int(start_text)
            end = min(int(end_text), file_size - 1) if end_text else file_size - 1
        else:
            suffix_length = int(end_text)
            if suffix_length <= 0:
                raise ValueError("Invalid suffix range.")
            start = max(file_size - suffix_length, 0)
            end = file_size - 1
    except ValueError as error:
        raise ValueError("Invalid byte range.") from error

    if start < 0 or start >= file_size or end < start:
        raise ValueError("Invalid byte range.")
    return start, end
