# TogetherCloud

TogetherCloud is a Flutter client for a self-hosted shared gallery for exactly
two accounts. Both users can upload, view, download, delete, and organize shared
photos and videos in albums. FastAPI authenticates all application APIs; SQLite
stores account, media, and album metadata, and original files stay on the
server's local filesystem.

There is no public registration. Provision the two accounts locally using the
one-time setup utility before signing in. See
[backend/README.md](backend/README.md) for safe setup, migration, and Tailscale
access instructions.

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
