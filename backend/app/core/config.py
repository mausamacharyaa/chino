from pathlib import Path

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

    def resolve_backend_path(self, path: Path) -> Path:
        if path.is_absolute():
            return path
        return (BACKEND_DIR / path).resolve()


settings = Settings()
