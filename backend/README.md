# TogetherCloud backend — Phase 1

Phase 1 provides a FastAPI application, SQLAlchemy engine/session configuration,
a SQLite default, a local disk storage service, and an infrastructure health
endpoint. It does not yet include authentication or media API routes.

Original files are written to the configured host directory with generated
32-character IDs. The service streams input in 1 MiB chunks, writes to a
temporary file before publishing it, validates IDs before filesystem access,
and does not expose storage paths through the API. Files should only be
reachable through authenticated API routes when those are added in later
phases.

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

Start the API from the repository root:

```powershell
backend\.venv\Scripts\python.exe -m uvicorn app.main:app --app-dir backend --host 127.0.0.1 --port 8000 --reload
```

Check `http://127.0.0.1:8000/health`. A healthy response reports database and
storage status plus available disk bytes; it does not reveal the storage path.
If either dependency health probe fails, the endpoint responds with HTTP 503
and a generic message, while the failure details remain in the server logs.
The host is bound to loopback by default. Remote access should be configured
through Tailscale in a later phase, not by exposing this port publicly.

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

The client can set `API_BASE_URL` at build/run time. Android Emulator uses
`http://10.0.2.2:8000`; desktop, web, and iOS Simulator default to
`http://127.0.0.1:8000`. Release builds should use HTTPS rather than Android's
debug-only cleartext allowance.
