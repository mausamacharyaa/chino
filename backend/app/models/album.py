from __future__ import annotations

from datetime import datetime

from sqlalchemy import DateTime, ForeignKey, Integer, String, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database.base import Base


class Album(Base):
    __tablename__ = "albums"

    id: Mapped[str] = mapped_column(String(32), primary_key=True)
    name: Mapped[str] = mapped_column(String(100), nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )
    media_links: Mapped[list[AlbumMedia]] = relationship(
        back_populates="album",
        cascade="all, delete-orphan",
        order_by="AlbumMedia.position",
    )

    @property
    def media_count(self) -> int:
        return len(self.media_links)


class AlbumMedia(Base):
    __tablename__ = "album_media"

    album_id: Mapped[str] = mapped_column(
        String(32),
        ForeignKey("albums.id", ondelete="CASCADE"),
        primary_key=True,
        index=True,
    )
    media_id: Mapped[str] = mapped_column(
        String(32),
        ForeignKey("media.id", ondelete="CASCADE"),
        primary_key=True,
        index=True,
    )
    position: Mapped[int] = mapped_column(Integer, nullable=False, default=0)

    album: Mapped[Album] = relationship(back_populates="media_links")
