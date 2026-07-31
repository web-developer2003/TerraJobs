# TerraJobs

A marketplace that connects day-labour workers (*mardikor*) with people who
hire them — replacing the Telegram-admin model with a self-serve app.

```
terrajobs/
  backend/   Django + DRF API, wallet ledger, real-time chat, notifications
  mobile/    Flutter app for iOS + Android
```

> **New here?** See [GETTING_STARTED.md](GETTING_STARTED.md) — how to run both
> halves and walk through the full flow with two accounts (one hirer, one
> worker), including ready-made demo logins.

## How it works

1. A **worker** registers, verifies identity via **myID**, sets a **daily rate**,
   and tops up a **commission wallet** (via Click/Payme).
2. A **hirer** posts a job (with a number of days) or browses workers and invites
   one. The job *pay* is settled in **cash/card directly** between the two — it
   never flows through the app.
3. When a worker is attached, the platform **commission** (15%, or 10% for loyal
   workers) is **reserved** from their wallet. It's **captured** as the hirer
   confirms each day's work, and **released** if the job is cancelled early.
4. Both sides chat in-app and rate each other afterwards. Disputes go to admin
   arbitration.

Holding only prepaid commission (never money moving between users) keeps the
regulatory surface small — but confirm the licensing structure with an Uzbek
fintech lawyer before launch (details in `backend/README.md`).

## Status by phase

| Phase | What | State |
|-------|------|-------|
| 1 | Data model + wallet ledger business logic | ✅ built & unit-tested |
| 2 | REST API (auth, jobs, wallet, reviews, chat, disputes) | ✅ built |
| 2 | myID verification + Click/Payme top-up | ⚙️ seams in place, need real credentials |
| 3 | Flutter app (iOS + Android) | ✅ built |
| 4 | Real-time chat (websockets) + push notifications | ✅ chat built; FCM seam in place |

"Seam in place" means the code path and data model are done; the third-party
call (myID OAuth, Click/Payme signing, Firebase send) is stubbed with a clear
`TODO` and needs your merchant/service credentials to go live.

## Get it running

Backend:
```bash
cd backend
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
python manage.py migrate
python manage.py seed_demo
python manage.py createsuperuser
python manage.py runserver 0.0.0.0:8000
```

Mobile (with the backend running):
```bash
cd mobile
flutter pub get
flutter run
```
(Do not run `flutter create .` — it would regenerate and revert the committed
platform config. Physical-device setup: see
[GETTING_STARTED.md](GETTING_STARTED.md) and [docs/IPHONE_TESTING.md](docs/IPHONE_TESTING.md).)

See `backend/README.md` and `mobile/README.md` for details and tests.

## What's left before launch

- Real myID OAuth, Click/Payme signing + verified callbacks, Firebase FCM.
- Redis channel layer for websockets in production; a cron/Celery job calling
  `jobs.services.run_auto_confirmations` every ~15 min.
- Worker safety features, hirer verification, store assets, and security review.
