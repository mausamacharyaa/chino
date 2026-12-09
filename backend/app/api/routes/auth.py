from datetime import datetime, timedelta, timezone
import logging

import jwt
from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pwdlib import PasswordHash
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.config import settings
from app.database.session import get_db
from app.models.user import User
from app.schemas.auth import AuthTokenResponse, LoginRequest, UserResponse

router = APIRouter(prefix="/auth", tags=["auth"])
_password_hash = PasswordHash.recommended()
_bearer_scheme = HTTPBearer(auto_error=False)
_JWT_ALGORITHM = "HS256"


@router.post("/login", response_model=AuthTokenResponse)
def login(
    request: LoginRequest,
    database: Session = Depends(get_db),
) -> AuthTokenResponse:
    if _account_count(database) != 2:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="The two TogetherCloud accounts are not provisioned.",
        )
    email = str(request.email).strip().lower()
    user = database.scalar(select(User).where(User.email == email))
    if user is None or not _password_hash.verify(request.password, user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid email or password.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return _token_response(user)


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer_scheme),
    database: Session = Depends(get_db),
) -> User:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise _unauthorized()

    try:
        payload = jwt.decode(
            credentials.credentials,
            settings.jwt_secret.get_secret_value(),
            algorithms=[_JWT_ALGORITHM],
            options={"require": ["exp", "sub"]},
        )
    except jwt.PyJWTError as error:
        raise _unauthorized() from error

    user_id = payload.get("sub")
    if not isinstance(user_id, str):
        raise _unauthorized()
    if _account_count(database) != 2:
        raise _unauthorized()
    user = database.get(User, user_id)
    if user is None:
        raise _unauthorized()
    return user


@router.get("/me", response_model=UserResponse)
def get_current_account(user: User = Depends(get_current_user)) -> User:
    return user


def _token_response(user: User) -> AuthTokenResponse:
    expires_at = datetime.now(timezone.utc) + timedelta(
        minutes=settings.jwt_access_token_minutes
    )
    access_token = jwt.encode(
        {"sub": user.id, "exp": expires_at},
        settings.jwt_secret.get_secret_value(),
        algorithm=_JWT_ALGORITHM,
    )
    return AuthTokenResponse(
        access_token=access_token,
        user=UserResponse(id=user.id, email=user.email),
    )


def _unauthorized() -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Authentication is required.",
        headers={"WWW-Authenticate": "Bearer"},
    )


def _account_count(database: Session) -> int:
    return database.scalar(select(func.count(User.id))) or 0
