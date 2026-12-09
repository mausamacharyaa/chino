from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field, field_validator


class AlbumNameRequest(BaseModel):
    name: str = Field(min_length=1, max_length=100)

    @field_validator("name")
    @classmethod
    def normalize_name(cls, value: str) -> str:
        name = value.strip()
        if not name:
            raise ValueError("Album name cannot be empty.")
        return name


class AlbumResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    name: str
    media_count: int
    created_at: datetime
    updated_at: datetime


class AlbumOrderRequest(BaseModel):
    media_ids: list[str]

    @field_validator("media_ids")
    @classmethod
    def require_unique_ids(cls, value: list[str]) -> list[str]:
        if len(value) != len(set(value)):
            raise ValueError("An album order cannot contain duplicate media IDs.")
        return value
