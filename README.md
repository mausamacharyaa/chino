# TogetherCloud

TogetherCloud is a Flutter client for a self-hosted media application. The
current client connects to the local FastAPI `/health` endpoint and displays
available server storage. Media, album, and account APIs are not implemented
yet, so those screens show honest empty or setup states instead of sample data.

## Run the backend

From the repository root in PowerShell:

```powershell
backend\.venv\Scripts\python.exe -m uvicorn app.main:app --app-dir backend --host 127.0.0.1 --port 8000 --reload
```

The backend uses SQLite and stores files on the configured host filesystem.
See [backend/README.md](backend/README.md) for setup, storage configuration,
and backend test commands.

## Run the Flutter app

For Windows desktop, macOS, iOS Simulator, or a local Flutter web session, the
default API URL is `http://127.0.0.1:8000`.

Android Emulator must use the host's emulator gateway:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

For Flutter web, use the configured local CORS port:

```powershell
flutter run -d chrome --web-port 5000 --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

Override `API_BASE_URL` with `--dart-define` when your development setup uses a
different reachable server address. The backend binds to loopback by default;
do not expose it directly to the public internet.

## Verify

```powershell
flutter analyze
flutter test
Push-Location backend
.\.venv\Scripts\python.exe -m pytest tests
Pop-Location
```
