# GLANCE-APP
GLANCE: smartphone app and backend for non-invasive screening support from photos.

## Run it

### Backend (FastAPI, `backend/`)
1. `cp .env.example .env` and fill it in. E-mail codes are sent from **glance.health@gmail.com**:
   put its Gmail **App Password** in `SMTP_PASSWORD` (Google Account > Security > 2-Step Verification > App passwords).
   Without it, codes are printed to the API console (dev only).
2. Google sign-in: put the **Web** OAuth client ID in `GOOGLE_CLIENT_ID` (extra Android/iOS IDs in `GOOGLE_CLIENT_IDS`).
   `GOOGLE_LOGIN_REQUIRES_EMAIL_CODE=true` adds the 6-digit e-mail step after Google (FR-1.4).
3. `docker compose up --build`, then `docker compose exec api alembic upgrade head`.
4. Tests: `pip install -r requirements-dev.txt && pytest` (SQLite, no Docker needed).

### App (Flutter, `frontend/`)
```
flutter pub get
flutter run --dart-define=API_BASE_URL=http://<host>:8000/v1 --dart-define=GOOGLE_SERVER_CLIENT_ID=<web-client-id>
flutter test
```
For Google on Android, add an Android OAuth client in Google Cloud for package `com.glance.glance_app`
with the SHA-1 from `cd android && ./gradlew signingReport`.
