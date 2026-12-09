# TogetherCloud backend

The FastAPI application provides a health endpoint, SQLite metadata storage,
local disk storage, email/password registration and login, and owner-protected
upload/list/download/delete endpoints for supported images and videos. Album
APIs, video streaming, and remote access are not implemented.

Original files are written to the configured host directory with generated
32-character IDs. The service streams input in 1 MiB chunks, writes to a
temporary file before publishing it, validates IDs before filesystem access,
and does not expose storage paths through the API. Original files remain on
the configured host filesystem. Uploads are limited to 500 MiB by default;
configure `TOGETHERCLOUD_MAX_UPLOAD_SIZE_BYTES` to change this limit.

## Windows setup

From the repository root in PowerShell:

```powershell
py -3.13 -m venv backend\.venv
backend\.venv\Scripts\python.exe -m pip install --upgrade pip
backend\.venv\Scripts\python.exe -m pip install -r backend\requirements.txt
Copy-Item backend\.env.example backend\.env
```

`.env` is optional; the application defaults to SQLite at
`backend\data\togethercloud.db` and files at `backend\storage`. To choose another
host directory, set `TOGETHERCLOUD_STORAGE_PATH` in `backend\.env`. Keep this
directory on the physical storage device with adequate backups and free space.
Never commit `.env` or private media.

Accounts use Argon2 password hashes and signed bearer tokens. Set a stable,
private `TOGETHERCLOUD_JWT_SECRET` in `backend\.env` before registering accounts
for persistent use; without it, a random development secret is generated at
each server start, invalidating existing sessions after a restart. Generate a
secret with `python -c "import secrets; print(secrets.token_urlsafe(48))"`.
Registration is enabled for local development. The first registered account
claims media records left unowned by the previous, unauthenticated version.
Keep the API on a trusted network; the development server does not provide
HTTPS or protection against public account-registration abuse.

Start the API from the repository root:

```powershell
backend\.venv\Scripts\python.exe -m uvicorn app.main:app --app-dir backend --host 0.0.0.0 --port 8000 --reload
```

Check `http://127.0.0.1:8000/health` on the host. A healthy response reports database and
storage status plus available disk bytes; it does not reveal the storage path.
If either dependency health probe fails, the endpoint responds with HTTP 503
and a generic message, while the failure details remain in the server logs.
For Android testing, bind to `0.0.0.0` to let the emulator or an Android phone
on the same trusted Wi-Fi network reach the service. Keep the port firewalled
and do not expose the development server to the public internet. Android
Emulator uses `http://10.0.2.2:8000`; physical devices need the computer's
reachable LAN IP as `API_BASE_URL`.

Run backend tests:

```powershell
Push-Location backend
.\.venv\Scripts\python.exe -m pytest tests
Pop-Location
```

## Flutter foundation

The existing Flutter entry point and platform projects are retained. Starter
feature directories are under `lib\core`, `lib\features`, and `lib\shared`.
The client uses Dio to call `/health`; Flutter web development is configured
for `http://localhost:5000` and `http://127.0.0.1:5000`. Run the web app with
`flutter run -d chrome --web-port 5000` so the browser origin matches the
backend CORS allowlist. Extend that allowlist deliberately when adding new
frontend origins or write APIs.

The client can set `API_BASE_URL` at build/run time. Android Emulator defaults
to `http://10.0.2.2:8000`; desktop, web, and iOS Simulator default to
`http://127.0.0.1:8000`. Physical Android devices must override the base URL
with the computer's LAN address. Release builds should use HTTPS rather than
Android's debug-only cleartext allowance.

`POST /auth/register` and `POST /auth/login` return bearer tokens. The Flutter
client keeps the token in secure device storage and sends it for media requests.
`POST /media/upload` accepts one multipart field named `file` per request;
`GET /media` accepts `limit` and `offset`; `GET /media/{id}/download` returns
the original file; and `DELETE /media/{id}` removes both the original and its
metadata after ownership is verified. The Flutter client selects multiple
files and uploads them one at a time, showing per-file progress and allowing
failed items to be retried. Gallery supports lazy pagination, full-screen photo
viewing, original downloads, and confirmed deletion. Video entries show a play
icon; playback and streaming are not implemented.
