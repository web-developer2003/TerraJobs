# TerraJobs — Backend

Marketplace connecting day-labour workers (*mardikor*) with people who hire
them, replacing the Telegram-admin model. Django + Django REST Framework.

## What this is (Phase 1)

The complete **domain model and business logic**: users & profiles, myID
verification, the job lifecycle, the commission **wallet ledger**, reviews,
chat, and disputes. The REST API endpoints and the Flutter app come in later
phases — this layer is what everything else builds on.

## How the money works

The job *payment* is settled in **cash/card directly between hirer and worker**
and never flows through the system. Only the platform **commission** moves, and
only through the worker's prepaid wallet:

| Event | Wallet operation |
|-------|------------------|
| Worker tops up (Click/Payme) | `TOPUP` → `available` |
| Worker is attached to a job | `RESERVE` → moves `available` → `reserved` |
| Hirer confirms a day's work | `CAPTURE` → leaves `reserved` (platform revenue) |
| Job cancelled before a day is done | `RELEASE` → `reserved` → `available` |
| Worker withdraws unused balance | `REFUND` |

Commission = `daily_rate × days × rate` (15% standard, 10% for loyal workers
with 50+ completed jobs — configurable in `settings.TERRAJOBS`). Because
commission is *reserved* the moment a worker accepts, the platform can never be
left chasing an unpayable debt. Every change writes an immutable `LedgerEntry`
with a balance snapshot, and money operations are idempotent via a `reference`
key, so retries never double-charge.

The arithmetic lives in `wallet/ledger_math.py` (no Django imports) and is the
single source of truth; the service layer (`wallet/services.py`,
`jobs/services.py`) wraps it with row locking and persistence.

## Run it locally

```bash
cd backend
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env            # then edit DJANGO_SECRET_KEY
python manage.py migrate
python manage.py seed_demo      # optional demo data
python manage.py createsuperuser
python manage.py runserver
```

Admin: http://127.0.0.1:8000/admin/ — inspect wallets, ledger entries and the
job lifecycle there.

## Tests

```bash
# Pure money math — runs without Django installed:
python3 tests/test_ledger_math.py

# Full ORM integration flow:
python manage.py test jobs -v 2
```

## Project layout

```
config/      project settings, urls, wsgi/asgi
accounts/    User, WorkerProfile, HirerProfile, Category, MyIDVerification
wallet/      Wallet, LedgerEntry, TopUp + ledger_math + services
jobs/        Job, JobApplication, JobDay, JobPhoto + lifecycle services
reviews/     two-sided Review + cached rating recompute
chat/        Conversation, Message
disputes/    Dispute (admin arbitration)
```

## Next phases

- **Phase 2 — REST API:** auth, endpoints for every flow, myID OAuth, and
  Click/Payme top-up integration (see `paytechuz`). Wire `run_auto_confirmations`
  to a cron/Celery beat (e.g. every 15 min).
- **Phase 3 — Flutter app** for iOS + Android.
- **Phase 4 —** websocket chat, push notifications, admin dispute tooling.

## ⚠️ Regulatory note (read before launch)

Holding workers' prepaid balances can classify you as a payment organisation
under Central Bank of Uzbekistan rules (minimum authorised capital was 20bn UZS
as of July 2025). The design keeps this surface small — the wallet is *prepaid
commission to the platform*, never a general-purpose balance moving between
users — but confirm the licensing structure with an Uzbek fintech lawyer, and
prefer letting a licensed provider (Click/Payme/a bank) custody the funds while
you track balances logically.
