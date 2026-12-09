import secrets
from pathlib import Path

from pydantic import Field, SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict

BACKEND_DIR = Path(__file__).resolve().parents[2]


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_prefix="TOGETHERCLOUD_",
        env_file=BACKEND_DIR / ".env",
        extra="ignore",
    )

    database_url: str = "sqlite:///./data/togethercloud.db"
    storage_path: Path = Path("./storage")
    max_upload_size_bytes: int = Field(default=500 * 1024 * 1024, gt=0)
    jwt_secret: SecretStr = Field(default_factory=lambda: SecretStr(secrets.token_urlsafe(32)))
    jwt_access_token_minutes: int = Field(default=60 * 24 * 7, gt=0)

    def resolve_backend_path(self, path: Path) -> Path:
        if path.is_absolute():
            return path
        return (BACKEND_DIR / path).resolve()


settings = Settings()
