# TerraJobs — Mobile App (Flutter)

iOS + Android client for the TerraJobs marketplace. One codebase, compiles to
native ARM (good performance on low-end Android phones common in Uzbekistan).

## Setup

This folder contains the Dart source (`lib/`) and `pubspec.yaml`. To turn it
into a runnable project, generate the native platform folders once:

```bash
cd mobile
flutter create .          # creates android/ ios/ etc. around the existing lib/
flutter pub get
```

Run against the backend (start the Django server first):

```bash
# Android emulator (reaches host at 10.0.2.2 by default):
flutter run

# iOS simulator or a custom API host:
flutter run --dart-define=API_BASE=http://localhost:8000
```

## Architecture

```
lib/
  core/        config, ApiClient (JWT + auto-refresh), TokenStore, formatting
  models/      User/WorkerProfile, Job/JobDay, Wallet, Chat
  providers/   AuthProvider, JobsProvider, WalletProvider (provider/ChangeNotifier)
  screens/     login, register, home (role-aware tabs), job detail,
               post job, wallet, chat (websocket), profile
  widgets/     JobCard
```

State management is `provider` (lightweight). Networking is the `http` package
with a small client that attaches the JWT and refreshes it once on a 401.

## Flows implemented

- **Auth:** register as worker or hirer, login by phone, secure token storage.
- **Worker:** browse the job feed, apply, set daily rate, verify myID, manage
  the commission wallet (balance, history, top-up), upload per-day proof photos.
- **Hirer:** post a job, review applicants, select (attach) a worker, confirm
  each day's work.
- **Both:** real-time chat per job over websockets (REST fallback), profile.

## Before store submission

- Run `flutter create .` to scaffold native projects, then set bundle IDs,
  app icons, and permissions (camera for proof photos, internet).
- Add Firebase (FCM) for push and wire device-token registration
  (`POST /api/devices/register/`) — the backend side is ready.
- Point `API_BASE` at your production HTTPS endpoint.
