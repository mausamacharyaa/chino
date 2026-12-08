import asyncio
from typing import Self

import httpx
import pytest
from sqlalchemy.exc import SQLAlchemyError

from app.main import app
from app.api.routes import health


def _get_health_response() -> httpx.Response:
    async def get_health_response() -> httpx.Response:
        transport = httpx.ASGITransport(app=app)
        async with httpx.AsyncClient(
            transport=transport,
            base_url="http://testserver",
        ) as client:
            return await client.get("/health")

    return asyncio.run(get_health_response())


def test_health_reports_database_and_storage_status() -> None:
    response = _get_health_response()

    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "ok"
    assert body["database"] == "ok"
    assert body["storage"] == "ok"
    assert body["available_bytes"] >= 0


def test_health_allows_configured_flutter_web_origin() -> None:
    async def get_preflight_response() -> httpx.Response:
        transport = httpx.ASGITransport(app=app)
        async with httpx.AsyncClient(
            transport=transport,
            base_url="http://testserver",
        ) as client:
            return await client.options(
                "/health",
                headers={
                    "Origin": "http://localhost:5000",
                    "Access-Control-Request-Method": "GET",
                    "Access-Control-Request-Headers": "Accept",
                },
            )

    response = asyncio.run(get_preflight_response())

    assert response.status_code == 200
    assert response.headers["access-control-allow-origin"] == "http://localhost:5000"


def test_health_returns_sanitized_unavailable_response_when_database_fails(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    class FailedConnection:
        def __enter__(self) -> Self:
            raise SQLAlchemyError("sqlite:///private/path/database.db")

        def __exit__(self, *args: object) -> None:
            return None

    monkeypatch.setattr(health.engine, "connect", lambda: FailedConnection())

    response = _get_health_response()

    assert response.status_code == 503
    assert response.json() == {"detail": "Service temporarily unavailable."}
    assert "private/path" not in response.text


def test_health_returns_sanitized_unavailable_response_when_storage_fails(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    def fail_storage_probe() -> int:
        raise OSError("E:\\private\\media")

    monkeypatch.setattr(
        health.local_storage,
        "available_bytes",
        fail_storage_probe,
    )

    response = _get_health_response()

    assert response.status_code == 503
    assert response.json() == {"detail": "Service temporarily unavailable."}
    assert "private" not in response.text
