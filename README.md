# TogetherCloud

TogetherCloud is a Flutter client for a self-hosted media application. It
connects to a local FastAPI service, uploads image and video originals to the
server's filesystem, and stores media metadata in SQLite. Album and account
management features are limited, but email/password accounts protect each
user's media.

## Run the backend

From the repository root in PowerShell:

```powershell
backend\.venv\Scripts\python.exe -m uvicorn app.main:app --app-dir backend --host 0.0.0.0 --port 8000 --reload
```

The backend uses SQLite and stores originals under `backend\storage` by
default. See [backend/README.md](backend/README.md) for setup and testing.

## Run the Flutter app

Desktop, web, and iOS Simulator default to `http://127.0.0.1:8000`.

Android Emulator defaults to the host's emulator gateway at
`http://10.0.2.2:8000`. A physical Android device must use the computer's
reachable LAN address instead, for example:

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000
```

Replace the example address with the computer's LAN IP. Keep the computer and
phone on the same trusted network and allow the backend port through the
computer's firewall. Do not expose the development server to the public
internet.

For Flutter web, use the configured local CORS port:

```powershell
flutter run -d chrome --web-port 5000 --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

Override `API_BASE_URL` with `--dart-define` if your setup uses another server
address. Android cleartext HTTP is enabled for debug builds only; use HTTPS for
release builds.

## Verify

```powershell
flutter analyze
flutter test
Push-Location backend
.\.venv\Scripts\python.exe -m pytest tests
Pop-Location
```
