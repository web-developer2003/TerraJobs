# Getting Started — TerraJobs

A hands-on guide to running TerraJobs locally and walking through the full
flow with **two accounts: one hirer and one worker**. The job *payment* is
settled in cash/card between the two people — only the platform **commission**
moves, through the worker's prepaid wallet.

---

## 1. Run the backend

```bash
cd backend
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env                 # then set a real DJANGO_SECRET_KEY
python manage.py migrate
python manage.py seed_demo           # creates demo accounts + a sample job
python manage.py createsuperuser     # so you can log into /admin/
python manage.py runserver 0.0.0.0:8000
```

Binding to `0.0.0.0` makes the API reachable both at `http://127.0.0.1:8000/`
(this machine, emulators) and at `http://<your-Mac-LAN-IP>:8000/` (physical
phones on the same Wi-Fi). The Django admin (inspect wallets, ledger entries,
and the job lifecycle) is at `http://127.0.0.1:8000/admin/`.

## 2. Run the mobile app

With the backend running, in a second terminal:

```bash
cd mobile
flutter pub get

# Android emulator (reaches your machine at 10.0.2.2 automatically):
flutter run

# iOS simulator (localhost works directly):
flutter run
```

> **Do NOT run `flutter create .`** — it regenerates the `android/` and `ios/`
> platform files and silently reverts this project's manifest/plist/gradle
> customizations (only `lib/main.dart` and the Xcode project file are
> protected via `.metadata` `unmanaged_files`). The platform folders are
> already committed; `flutter pub get` is all the setup needed.

### Physical iPhone / Android phone (same Wi-Fi as your Mac)

1. Find your Mac's LAN IP:

   ```bash
   ipconfig getifaddr en0        # Wi-Fi; try en1 if this prints nothing
   ```

2. Make sure the backend was started with `runserver 0.0.0.0:8000` (section 1).

3. Run on the device, pointing the app at your Mac:

   ```bash
   flutter devices               # note your phone's device id
   flutter run -d <device-id> --dart-define=API_BASE=http://<LAN-IP>:8000
   ```

For iPhone specifically — free-Apple-ID code signing, enabling Developer
Mode, trusting the developer certificate — follow
[docs/IPHONE_TESTING.md](docs/IPHONE_TESTING.md) once before the first run.

---

## 3. The two demo accounts

`seed_demo` creates a ready-to-use pair so you can see the whole flow without
any setup. Both use the password **`demo12345`** and log in **by phone number**.

| Role   | Phone           | Password    | Starts with |
|--------|-----------------|-------------|-------------|
| Worker | `+998901112233` | `demo12345` | myID verified, wallet funded with 200,000 UZS, daily rate 150,000, a posted job to apply to |
| Hirer  | `+998907778899` | `demo12345` | One posted job: *"Deep clean 3-room apartment"* (2 days, Yunusobod) |

To test the two sides at once, the easiest options are:

- **Two emulators / a phone + an emulator** — log in as the hirer on one, the
  worker on the other.
- **One device** — do the hirer's steps, then log out (Profile → Log out) and
  log back in as the worker, and vice-versa.

You can also skip the demo accounts and **register your own pair** (next section).

## 4. Register your own accounts

On the app's first screen choose **Register**, then create each account:

- **A worker account** — pick role *Worker*, enter a phone (e.g.
  `+998900000001`), a password (6+ chars), and a first name.
- **A hirer account** — register again (role *Hirer*) with a different phone
  (e.g. `+998900000002`).

A fresh worker still needs three things before they can take jobs:

1. **Verify identity (myID)** — Profile → *Verify myID*. (Locally this uses a
   stubbed verification, so it succeeds without real myID credentials.)
2. **Set a daily rate** — Profile → set your *daily rate* in UZS.
3. **Top up the commission wallet** — Wallet → *Top up*. The minimum balance to
   accept jobs is 50,000 UZS. (Click/Payme are stubbed locally; the demo worker
   is pre-funded so you can skip this with the seeded account.)

---

## 5. End-to-end walkthrough (hirer ↔ worker)

This is the core loop. Steps alternate between the two accounts — the **[H]**
and **[W]** tags show who acts.

1. **[H] Post a job.** Hirer → *Post a job*: choose a category, title, city,
   and the **number of days**. The job goes live as **Posted**. The pay
   (`daily rate × days`) is informational only — it's paid in cash/card
   directly; it never flows through the app.

2. **[W] Apply** (or **[H] invite**). The worker sees the job in the feed and
   taps *Apply*. Alternatively the hirer can browse workers and **offer** the
   job to a specific one, who then **accepts** the offer.

3. **[H] Select the worker (attach).** Hirer opens the job → *Applicants* →
   selects a worker. At this moment the platform **commission is reserved** from
   that worker's wallet (15%, or 10% for loyal workers with 50+ completed jobs).
   For the demo worker: 150,000 × 2 days × 15% = **45,000 UZS** moves from
   *available* to *reserved*. Job status → **Attached**.

4. **[H/W] Start the job.** Either side marks it started → **In progress**.

5. **[W] Upload proof, each day.** For every day, the worker uploads a proof
   photo (camera) and marks the day done. Status → **Proof uploaded**.

6. **[H] Confirm each day.** The hirer confirms the day's work. Each confirmation
   **captures** that day's share of the commission (it becomes platform revenue
   and leaves the worker's *reserved* balance). When **all days are confirmed**,
   the job is **Completed**. If the hirer goes silent, a day auto-confirms after
   48 hours.

7. **Rate each other.** Once completed, both sides leave a 1–5 star review, which
   updates the other party's cached rating.

**Cancelling:** before a job is finished either side can cancel it. Any
**uncaptured** commission is **released** back to the worker's *available*
balance — so an accepted-but-cancelled job costs the worker nothing.

Throughout, both sides can open the **in-app chat** for that job (real-time over
websockets, with a REST fallback).

---

## 6. Watch the money move

Open the **Wallet** screen as the worker (or the admin at `/admin/` →
*Ledger entries*) and follow the same job through its stages:

| Step | Wallet effect | available | reserved |
|------|---------------|-----------|----------|
| Start (demo worker) | — | 200,000 | 0 |
| Hirer attaches worker | RESERVE 45,000 | 155,000 | 45,000 |
| Day 1 confirmed | CAPTURE 22,500 | 155,000 | 22,500 |
| Day 2 confirmed → Completed | CAPTURE 22,500 | 155,000 | 0 |

Every change writes an immutable `LedgerEntry` with a running balance snapshot,
and operations are idempotent, so retries never double-charge.

---

## 7. Quick API smoke test (optional, no app needed)

```bash
# Log in as the demo hirer to get a JWT:
curl -X POST http://127.0.0.1:8000/api/auth/login/ \
  -H 'Content-Type: application/json' \
  -d '{"phone": "+998907778899", "password": "demo12345"}'

# Use the returned "access" token:
curl http://127.0.0.1:8000/api/jobs/ \
  -H 'Authorization: Bearer <access-token>'
```

Key endpoints: `POST /api/auth/register/`, `POST /api/auth/login/`,
`GET /api/jobs/`, `POST /api/jobs/<id>/apply/`, `POST /api/jobs/<id>/attach/`,
`POST /api/jobs/<id>/start/`, `POST /api/job-days/<id>/upload-proof/`,
`POST /api/job-days/<id>/confirm/`, `GET /api/wallet/`, `GET /api/wallet/ledger/`.

---

## Troubleshooting

- **App can't reach the backend.** On the Android emulator the host is
  `10.0.2.2`, not `localhost`. On iOS simulator `localhost` works. For a
  physical device, start the backend on `0.0.0.0:8000` and pass
  `--dart-define=API_BASE=http://<your-Mac-LAN-IP>:8000` (see section 2;
  iPhone-specific issues: `docs/IPHONE_TESTING.md`).
- **Worker can't accept a job.** Check they're myID-verified, have a daily rate
  set, and a wallet balance of at least 50,000 UZS.
- **`seed_demo` did nothing new.** It's idempotent (`get_or_create`); the demo
  accounts and job already exist. Inspect them in `/admin/`.
