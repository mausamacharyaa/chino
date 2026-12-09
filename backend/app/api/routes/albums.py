import logging
from uuid import uuid4

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy import func, select
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session, selectinload

from app.api.routes.auth import get_current_user
from app.database.session import get_db
from app.models.album import Album, AlbumMedia
from app.models.media import MediaItem
from app.models.user import User
from app.schemas.album import AlbumNameRequest, AlbumOrderRequest, AlbumResponse
from app.schemas.media import MediaResponse

router = APIRouter(prefix="/albums", tags=["albums"])
logger = logging.getLogger(__name__)


@router.get("", response_model=list[AlbumResponse])
def list_albums(
    database: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> list[Album]:
    return list(
        database.scalars(
            select(Album)
            .options(selectinload(Album.media_links))
            .order_by(Album.created_at, Album.name)
        )
    )


@router.post("", response_model=AlbumResponse, status_code=status.HTTP_201_CREATED)
def create_album(
    request: AlbumNameRequest,
    database: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Album:
    album = Album(id=uuid4().hex, name=request.name)
    database.add(album)
    _commit(database, "The album could not be created.")
    database.refresh(album)
    return album


@router.patch("/{album_id}", response_model=AlbumResponse)
def rename_album(
    album_id: str,
    request: AlbumNameRequest,
    database: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Album:
    album = _get_album(database, album_id)
    album.name = request.name
    _commit(database, "The album could not be renamed.")
    database.refresh(album)
    return album


@router.get("/{album_id}/media", response_model=list[MediaResponse])
def list_album_media(
    album_id: str,
    database: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> list[MediaItem]:
    _get_album(database, album_id)
    statement = (
        select(MediaItem)
        .join(AlbumMedia, AlbumMedia.media_id == MediaItem.id)
        .where(AlbumMedia.album_id == album_id)
        .options(selectinload(MediaItem.uploader))
        .order_by(AlbumMedia.position, MediaItem.created_at.desc())
    )
    return list(database.scalars(statement))


@router.put(
    "/{album_id}/media/{media_id}",
    status_code=status.HTTP_204_NO_CONTENT,
)
def add_media_to_album(
    album_id: str,
    media_id: str,
    database: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Response:
    _get_album(database, album_id)
    if database.get(MediaItem, media_id) is None:
        raise HTTPException(status_code=404, detail="Media not found.")

    link = database.get(AlbumMedia, (album_id, media_id))
    if link is None:
        last_position = database.scalar(
            select(func.max(AlbumMedia.position)).where(
                AlbumMedia.album_id == album_id
            )
        )
        database.add(
            AlbumMedia(
                album_id=album_id,
                media_id=media_id,
                position=(last_position if last_position is not None else -1) + 1,
            )
        )
        _commit(database, "Media could not be added to the album.")
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.delete(
    "/{album_id}/media/{media_id}",
    status_code=status.HTTP_204_NO_CONTENT,
)
def remove_media_from_album(
    album_id: str,
    media_id: str,
    database: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Response:
    _get_album(database, album_id)
    link = database.get(AlbumMedia, (album_id, media_id))
    if link is None:
        raise HTTPException(status_code=404, detail="Album media was not found.")
    database.delete(link)
    _commit(database, "Media could not be removed from the album.")
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.put("/{album_id}/order", status_code=status.HTTP_204_NO_CONTENT)
def order_album_media(
    album_id: str,
    request: AlbumOrderRequest,
    database: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Response:
    _get_album(database, album_id)
    links = list(
        database.scalars(
            select(AlbumMedia).where(AlbumMedia.album_id == album_id)
        )
    )
    link_by_media_id = {link.media_id: link for link in links}
    if set(request.media_ids) != set(link_by_media_id):
        raise HTTPException(
            status_code=422,
            detail="The order must contain every album media ID exactly once.",
        )
    for position, media_id in enumerate(request.media_ids):
        link_by_media_id[media_id].position = position
    _commit(database, "The album order could not be saved.")
    return Response(status_code=status.HTTP_204_NO_CONTENT)


def _get_album(database: Session, album_id: str) -> Album:
    album = database.get(Album, album_id)
    if album is None:
        raise HTTPException(status_code=404, detail="Album not found.")
    return album


def _commit(database: Session, message: str) -> None:
    try:
        database.commit()
    except SQLAlchemyError as error:
        database.rollback()
        logger.exception("Album persistence failed.")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=message,
        ) from error
