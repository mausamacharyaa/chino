# TogetherCloud backend

TogetherCloud is a self-hosted shared gallery for exactly two accounts. The
FastAPI service stores originals on the host filesystem and account, media, and
album metadata in SQLite. Public registration is disabled. Login is the only
unauthenticated application endpoint; health, media, and album APIs require a
bearer token. API documentation and OpenAPI routes are disabled.

The additive startup migration retains the existing `media.owner_id` column
and records, adds uploader attribution, and creates the shared album tables.
Existing originals are not moved or deleted. The one-time account setup
attributes legacy media without an uploader to the second account.

## Windows setup

From the repository root in PowerShell:

```powershell
py -3.13 -m venv backend\.venv
backend\.venv\Scripts\python.exe -m pip install --upgrade pip
backend\.venv\Scripts\python.exe -m pip install -r backend\requirements.txt
Copy-Item backend\.env.example backend\.env
```

By default, SQLite is stored at `backend\data\togethercloud.db` and originals
at `backend\storage`. Configure `TOGETHERCLOUD_DATABASE_URL` and
`TOGETHERCLOUD_STORAGE_PATH` in `backend\.env` before first use to select
different local paths. Keep originals on the host's physical disk and include
the database and storage directory in your backup plan. Never commit `.env` or
private media.

## Provision the two accounts

Run this locally to reach exactly two accounts:

```powershell
Push-Location backend
.\.venv\Scripts\python.exe -m app.bootstrap_users
Pop-Location
```

With no existing account, the utility prompts for two distinct email addresses
and passwords. With one existing account, it displays that account's email,
preserves its ID and password hash, and prompts only for the second account.
Passwords are hidden while typing, must be 12–128 characters, and are stored
as Argon2 hashes. The utility generates and saves a persistent JWT secret in
the ignored `backend\.env` if one is not already configured, and assigns
legacy media with no uploader to the second account. It refuses to modify
databases with two or more existing accounts; it never deletes or replaces an
account. Restart the backend after setup so it loads the persistent secret.
Do not copy the secret into source control or chat.

The API rejects login and all authenticated requests unless exactly two account
records exist. There is no `/auth/register` endpoint. If account setup fails,
resolve the database state locally rather than enabling public registration.

## Run and connect

Start the backend from the repository root:

```powershell
backend\.venv\Scripts\python.exe -m uvicorn app.main:app --app-dir backend --host 0.0.0.0 --port 8000
```

The Home screen's server status card uses the authenticated `/health` endpoint
and reports database/storage availability and free disk space. Android Emulator
uses `http://10.0.2.2:8000`; desktop and iOS Simulator default to
`http://127.0.0.1:8000`. A physical phone on the same trusted Wi-Fi needs the
host's LAN IP and a matching debug firewall rule:

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000
```

Replace the example address with the actual host address. `API_BASE_URL` is
the single Flutter configuration point; do not hardcode addresses into feature
services. Release builds should use HTTPS.

### Private Tailscale access

For private remote access, install and sign in to Tailscale on both the host
and phone, and place both devices in the same tailnet. The host currently has
Tailscale installed, but the phone must also join before remote testing. On the
host, obtain its Tailscale IPv4 address with `tailscale ip -4`. Bind Uvicorn
only to that interface address where available:

```powershell
backend\.venv\Scripts\python.exe -m uvicorn app.main:app --app-dir backend --host 100.x.y.z --port 8000
```

Then run the Flutter app with that private address:

```powershell
flutter run --dart-define=API_BASE_URL=http://100.x.y.z:8000
```

Replace `100.x.y.z` with the host's Tailscale IP. Do not use Tailscale Funnel,
port forwarding, or a public endpoint. Keep TogetherCloud authentication
enabled even inside the tailnet. If Tailscale is not available on the phone,
remote access is not yet possible. Use Tailscale Serve for HTTPS in release
deployments.

## API behavior

- `POST /auth/login` checks one of the two provisioned accounts and returns a
  bearer token.
- `GET /auth/me`, `GET /health`, and all media/album routes require that token.
- `POST /media/upload` streams a validated image/video to local disk and saves
  uploader, filename, content type, size, and date metadata in SQLite.
- `GET /media` returns shared media with uploader/date attribution and supports
  `limit`/`offset` pagination.
- `GET /media/{id}/download` returns the original file.
- `GET /media/{id}/stream` supports authenticated byte ranges for video
  playback and seeking.
- `DELETE /media/{id}` lets either authorized account remove the original and
  its album links.
- `/albums` supports shared album creation, renaming, membership, and ordering.

Uploads are limited to 500 MiB by default; configure
`TOGETHERCLOUD_MAX_UPLOAD_SIZE_BYTES` to change the limit. The supported image
and video extensions and file signatures are validated before storage.

Run backend tests:

```powershell
Push-Location backend
.\.venv\Scripts\python.exe -m pytest tests
Pop-Location
```
