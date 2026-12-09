import getpass
import os
import secrets
import sys
from uuid import uuid4

from pydantic import EmailStr, TypeAdapter, ValidationError
from pwdlib import PasswordHash
from sqlalchemy import func, select, update
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from sqlalchemy.orm import Session

from app.core.config import BACKEND_DIR
from app.database.session import SessionLocal
from app.main import initialize_database
from app.models.media import MediaItem
from app.models.user import User

_password_hash = PasswordHash.recommended()
_email_adapter = TypeAdapter(EmailStr)


def main() -> int:
    try:
        _ensure_stable_jwt_secret()
        initialize_database()
        with SessionLocal() as database:
            _create_two_accounts(database)
    except (IntegrityError, SQLAlchemyError, OSError, RuntimeError, ValueError) as error:
        print(f"Account setup failed: {error}", file=sys.stderr)
        return 1
    print("Both TogetherCloud accounts are provisioned.")
    print("Restart the backend to load the persistent JWT secret.")
    return 0


def _create_two_accounts(database: Session) -> None:
    existing_users = list(database.scalars(select(User).order_by(User.email)))
    if not existing_users:
        first_email, first_password = _prompt_for_account("First")
        second_email, second_password = _prompt_for_account("Second")
        provision_two_accounts(
            database,
            first_email,
            first_password,
            second_email,
            second_password,
        )
        return
    if len(existing_users) == 1:
        existing_user = existing_users[0]
        print(f"Preserving the existing account: {existing_user.email}")
        second_email, second_password = _prompt_for_account("Second")
        provision_second_account(database, second_email, second_password)
        return
    raise RuntimeError(
        "Account setup only supports zero or one existing account. "
        "No accounts or media were changed."
    )


def provision_two_accounts(
    database: Session,
    first_email: str,
    first_password: str,
    second_email: str,
    second_password: str,
) -> tuple[User, User]:
    existing_count = database.scalar(select(func.count(User.id))) or 0
    if existing_count != 0:
        raise RuntimeError(
            "Account setup only runs on an empty users table; no accounts were changed."
        )
    first_email = str(_email_adapter.validate_python(first_email)).lower()
    second_email = str(_email_adapter.validate_python(second_email)).lower()
    if first_email == second_email:
        raise ValueError("The two account email addresses must be different.")
    if not 12 <= len(first_password) <= 128 or not 12 <= len(second_password) <= 128:
        raise ValueError("Passwords must contain 12 to 128 characters.")

    first_user = _new_user(first_email, first_password)
    second_user = _new_user(second_email, second_password)
    database.add_all((first_user, second_user))
    database.flush()
    _assign_legacy_media(database, second_user)
    database.commit()
    return first_user, second_user


def provision_second_account(
    database: Session,
    email: str,
    password: str,
) -> User:
    existing_users = list(database.scalars(select(User)))
    if len(existing_users) != 1:
        raise RuntimeError(
            "Adding the second account requires exactly one existing account."
        )
    email = str(_email_adapter.validate_python(email)).lower()
    if email == existing_users[0].email.lower():
        raise ValueError("The two account email addresses must be different.")
    if not 12 <= len(password) <= 128:
        raise ValueError("Passwords must contain 12 to 128 characters.")

    second_user = _new_user(email, password)
    database.add(second_user)
    database.flush()
    _assign_legacy_media(database, second_user)
    database.commit()
    return second_user


def _new_user(email: str, password: str) -> User:
    return User(
        id=uuid4().hex,
        email=email,
        password_hash=_password_hash.hash(password),
    )


def _assign_legacy_media(database: Session, second_user: User) -> None:
    database.execute(
        update(MediaItem)
        .where(MediaItem.uploader_id.is_(None))
        .values(uploader_id=second_user.id)
    )


def _prompt_for_account(label: str) -> tuple[str, str]:
    while True:
        email_input = input(f"{label} account email: ").strip()
        try:
            email = str(_email_adapter.validate_python(email_input)).lower()
        except ValidationError:
            print("Enter a valid email address.", file=sys.stderr)
            continue
        password = getpass.getpass(f"{label} account password (12+ characters): ")
        if not 12 <= len(password) <= 128:
            print("Password must contain 12 to 128 characters.", file=sys.stderr)
            continue
        confirmation = getpass.getpass("Confirm password: ")
        if password != confirmation:
            print("Passwords did not match.", file=sys.stderr)
            continue
        return email, password


def _ensure_stable_jwt_secret() -> None:
    if os.environ.get("TOGETHERCLOUD_JWT_SECRET"):
        return

    env_file = BACKEND_DIR / ".env"
    existing = env_file.read_text(encoding="utf-8") if env_file.is_file() else ""
    for line in existing.splitlines():
        key, separator, value = line.partition("=")
        if separator and key.strip() == "TOGETHERCLOUD_JWT_SECRET":
            if value.strip():
                return
            raise RuntimeError(
                "TOGETHERCLOUD_JWT_SECRET is present but empty in backend/.env."
            )

    secret = secrets.token_urlsafe(48)
    separator = "" if not existing or existing.endswith(("\n", "\r")) else "\n"
    with env_file.open("a", encoding="utf-8") as env:
        env.write(f"{separator}TOGETHERCLOUD_JWT_SECRET={secret}\n")


if __name__ == "__main__":
    raise SystemExit(main())
