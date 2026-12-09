from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict


class MediaResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    filename: str
    media_type: Literal["image", "video"]
    content_type: str
    size_bytes: int
    uploader_email: str | None
    created_at: datetime
