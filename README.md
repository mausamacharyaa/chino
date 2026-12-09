Chino ☁️

Your memories. Your private cloud. Your people.

Chino is a private, self-hosted photo and video sharing application built with Flutter and FastAPI. It provides a shared space for two authorized users to upload, view, download, organize, and manage their memories.

Unlike traditional cloud storage services, Chino is designed to store original media on your own hardware, giving you greater control over your files and privacy.

📱 Download

Latest Release: v1.0.0

"⬇️ Download Chino for Android" 
sha256:9717e730f46d30a09c40cfdb6d29eb71373615a521be7dd69efcab665fc288d5

Download the "app-release.apk" file from the release assets and install it on your Android device.

«Note: Chino requires its backend server to be running and accessible. Installing the APK alone does not provide cloud storage.»

✨ Features

- Private Authentication – Separate login credentials for two authorized users.
- Shared Gallery – Both users can access the same collection of uploaded photos and videos.
- Media Uploads – Upload photos and videos directly from your device.
- Media Downloads – Download shared media to your phone.
- Shared Albums – Create and manage albums together.
- Self-Hosted Storage – Original media files are stored on your own storage hardware.
- Private Access – Protected backend endpoints require authentication.

🛠️ Tech Stack

Technology| Purpose
Flutter & Dart| Mobile application
Python| Backend development
FastAPI| REST API
SQLite| Database
SQLAlchemy| Database management
JWT| Authentication
Argon2| Password hashing
Local Filesystem| Original media storage

🏗️ Architecture

Chino uses a client-server architecture.

- Frontend: Flutter Android application.
- Backend: Python FastAPI server.
- Database: SQLite stores account information, media metadata, and album information.
- Storage: Original photos and videos are stored on the host machine's filesystem.

The mobile application communicates with the backend to upload, retrieve, and manage media.

🔒 Privacy & Security

- Access is restricted to two provisioned user accounts.
- Passwords are stored as secure hashes.
- Protected API endpoints require authentication.
- Original media is stored on personal hardware rather than GitHub.
- Database files, uploaded media, and environment secrets should never be committed to the public repository.

Remote access requires a secure network connection to the host server. The backend should not be exposed directly to the public internet.

🚀 Project Status

Version: 1.0.0
Platform: Android
Development Status: Initial release

⚙️ Important Requirements

- A running Chino backend server.
- A configured media storage directory.
- Network connectivity between the mobile application and backend.
- Two provisioned user accounts.

The host machine must remain online and the backend must be running for the application to access its stored media.

👨‍💻 Developer

Mausam Sharma

Built with Flutter, Python, and a little love for keeping memories together. ❤️

---

Chino – A private space for the moments that matter.
