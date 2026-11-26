# Park Keys — Community Queue System

**100% Dart + Flutter.** No Python, no Docker, no database install.

```
Park-keyss-main/
├── server/                Dart API (shelf)          -> dart run bin/server.dart
│   ├── pubspec.yaml       packages list (like package.json)
│   ├── .env.example       copy to .env: Gmail, admin key, secret
│   ├── bin/server.dart    starts the server
│   └── lib/
│       ├── app.dart       all routes: auth, passenger, driver, admin
│       ├── db.dart        saves everything to data/parkkeys.json
│       ├── ml.dart        wait-time prediction (pure Dart regression)
│       ├── mailer.dart    Gmail code emails
│       └── util.dart      settings, bcrypt (in an isolate), tokens
└── frontend/              Flutter web app           -> flutter run -d chrome
```

## What's new in this version
* **New design ("Pila")**: flat sticker-style cards, warm yellow + navy, light and dark mode. New login, a **one-page register** (no more step wizard), and new passenger and driver dashboards.
* **Your six tricycle pictures** (`frontend/assets/trikes/`) drive across the landing page, login and register, and are used as route tiles. Each route gets its own tricycle colour.
* **Live, no refresh**: the server has a long-poll endpoint (`GET /live/wait`). Any change (new driver, approval, queue move, delete) wakes every open screen at once.
* **Admin can delete** a passenger, a driver or a route (Drivers / Passengers / Routes tabs, with a confirm pop-up). Deleting really removes the rows from `server/data/parkkeys.json` (account, queue spot, spot requests, e-mail codes; for a route: its queue, requests and samples, and everyone's "My place" on it). A deleted person who is logged in is signed out immediately.
* **Driver registration needs admin approval; passenger does not** (same as before, and the driver screen now flips to "approved" by itself).

## Run it (2 terminals)

**Terminal 1 — API**
```bash
cd server
copy .env.example .env        # Mac/Linux: cp .env.example .env   (then edit it)
dart pub get
dart run bin/server.dart
```
It prints `Park Keys API running on http://127.0.0.1:8000`.

**Terminal 2 — app**
```bash
cd frontend
flutter pub get
flutter run -d chrome
```

## Accounts
| Role | How |
|---|---|
| Passenger | Register in the app. Active immediately. Can save a favorite route ("My place") shown in the header. |
| Driver | Register in the app with a **plate number**. Waits for an admin to approve (bell → Approve). |
| Admin | **Not in the register page.** Created from `server/.env` when the server starts: `ADMIN_USERNAME`, `ADMIN_PASSWORD`, `ADMIN_EMAIL` (login codes go to that email). |

## Gmail codes + Remember me
1. Google Account → Security → 2-Step Verification ON → *App passwords* → create one.
2. In `server/.env`: `SMTP_USER=yourname@gmail.com`, `SMTP_PASS=xxxx xxxx xxxx xxxx`. Never share/commit `.env`.
3. Restart the server. With `SMTP_USER` empty the codes are printed in the server terminal (or set `DEMO_MODE=true` to show them on screen) — good for testing.

* Register: email code verifies your Gmail.
* Login: username + password → code emailed → in.
* **Remember me (3 days):** after one successful code login, that device skips the code for 3 days. After 3 days the app logs out by itself and the next login emails a new code (`REMEMBER_DAYS`).

## Where is the data?
`server/data/parkkeys.json` (created automatically). Delete the file to start fresh. Later you can swap `db.dart` for PostgreSQL without touching the app.

## Machine learning (`server/lib/ml.dart`)
Predicts minutes until a driver is called from position, rush hour, weekend and route. Starts from synthetic "typical terminal" data, and **Admin → Home → Retrain** blends in real waits saved when an admin taps "#1 has left" (weighted 5x). Philippine time (UTC+8). It is a pure-Dart linear regression (scikit-learn is Python-only), so it is simpler than the old gradient-boosting model.

## What is a `.yaml` / `.yml` file?
Just a settings text file. `pubspec.yaml` lists the Dart/Flutter packages and assets (needed). `docker-compose.yml` was only for starting Python + PostgreSQL in Docker — **removed, you don't need it**.

## Before going live
Long random `SECRET_KEY`, new `ADMIN_SIGNUP_KEY`, `DEMO_MODE=false`, serve over HTTPS, and build the app with `flutter build web --dart-define=API_URL=https://your-api`.
