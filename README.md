# TerraJobs

A mobile two-sided marketplace for informal day labour in Uzbekistan. It connects day
labourers (*mardikor*) with the people who hire them, replacing roadside gathering points and
Telegram-group admins with a self-serve app.

```
terrajobs/
  backend/   Django + DRF API, commission wallet ledger, real-time chat, notifications
  mobile/    Flutter app for iOS and Android (Uzbek, Russian, English)
  docs/      design documents, release checklist, device-testing notes
```

> **New here?** [GETTING_STARTED.md](GETTING_STARTED.md) shows how to run both halves and walk
> through the full flow with two accounts, one hirer and one worker.

## Academic context

This is the final project for **Scientific Research and Communication (SRC)**, School of
Engineering, BSc in Computer Science, Central Asian University (Fall 2026).

| | |
|---|---|
| Author | Jamshid Vakhobov (ID 230165, group CS-1, batch 3) |
| Instructor | Dr. Eugene Castro |
| Paper | *A Mobile Two-Sided Marketplace for Informal Day Labour in Uzbekistan* (IEEE, IMRaD) |

This repository was used for the MedScan UZ project until 9 December 2026, when the course
project changed to TerraJobs. MedScan UZ, with its full history, is now in
[`web-developer2003/MedScanUZ-archive`](https://github.com/web-developer2003/MedScanUZ-archive).

## The problem

Day work in Uzbekistan is still arranged in person. A worker travels to a roadside point or
follows posts in a Telegram group, then waits, unpaid, without knowing whether any work exists
that day. Hirers choose among strangers, so a skilled newcomer stays invisible. And a platform
that wanted to help cannot simply route cash wages through itself: that would make it a payment
organisation that needs a licence.

## Research questions

- **RQ1.** To what extent does a mobile two-sided marketplace that shows informal day-labour
  demand before travel shorten hirers' time-to-hire and workers' unpaid travel and waiting time,
  compared with the roadside-market and Telegram-group hiring it replaces in Uzbekistan?
- **RQ2.** To what extent can a mobile day-labour marketplace in Uzbekistan's cash-wage informal
  economy collect its commission correctly through prepaid-commission escrow (a
  reserve–capture–release ledger that never handles wages) when requests are retried or arrive
  concurrently?
- **RQ3.** How strongly does completion-derived reputation (a record built from confirmed
  work-days, proof photographs and two-sided reviews) influence which applicants hirers select,
  and what share of hires still goes to workers with no record yet?

## Research objectives

The general objective is to design, implement and evaluate a marketplace that makes informal
day work visible before travel, collects its commission without handling wages, and builds a
portable work record from completed jobs, and to measure in a district-level pilot, with
metrics fixed in advance, how far these mechanisms change how quickly and how safely day labour
is matched.

- **O1 (RQ1).** Survey current hiring at roadside points and in Telegram groups to set a
  baseline for time-to-hire and for workers' travel and waiting time, run a four-week pilot in
  one Tashkent district, and report the change against that baseline with fill and completion
  rates, all with 95 % confidence intervals.
- **O2 (RQ2).** Extend the test suite with randomised operation sequences and concurrent
  requests, and report invariant violations (negative balances, reserved commission that differs
  from the sum of uncaptured shares, capture above reservation) and duplicate charges, against a
  target of zero.
- **O3 (RQ3).** Log each applicant's record at every pilot hire, and report the gap in rating and
  completed jobs between selected and non-selected applicants and the share of hires that went to
  workers with no prior record.

## Where the project stands

The build phase is complete; the evaluation has not started. **No baseline survey and no pilot
have been run, so no user-facing outcome (time-to-hire, completion, selection behaviour,
revenue) is claimed anywhere in this repository.**

Measured on this tree, 9 December 2026:

| Check | Result |
|---|---|
| Backend test suite (`python manage.py test`) | 344 of 344 passed, 117 s |
| Flutter test suite (`flutter test`) | 513 passed, 2 failed: the two `inbox_screen_test` cases open a real WebSocket and fail without network access |

| Part | State |
|---|---|
| Job lifecycle and crews | Implemented: posting, applications and offers, several workers per job, per-day proof and confirmation, cancellation, completion. The auto-confirmation task is not scheduled yet. |
| Commission ledger | Implemented and tested: TOPUP, RESERVE, CAPTURE, RELEASE, REFUND with row locking and idempotent references. Randomised and concurrent verification (O2) not written yet. |
| Trust and privacy | Implemented: address shown only to the parties, EXIF stripped from proof photos, reviews, disputes, job-scoped chat. The API accepts reviews in both directions; the app so far lets only the hirer rate. |
| Identity and payments | Seams only: myID returns a stub identity; Click and Payme callbacks stay off until merchant keys exist; a legal opinion on the wallet is still needed. |
| Baseline survey (E1) and pilot (E2) | Designed, not started. No participant recruited. |

## How it works

1. A **worker** registers, verifies identity through **myID**, sets a **daily rate** and tops up
   a **commission wallet** (Click or Payme).
2. A **hirer** posts a job (number of days and workers) or invites a worker directly. The
   **wage** is settled in cash or by card between the two and never passes through the app.
3. When a worker is attached, the platform **commission** (15 %, or 10 % for workers with 50 or
   more completed jobs) is **reserved** from the worker's wallet, **captured** as the hirer
   confirms each day, and **released** if the job ends early.
4. Both sides chat in the app. When the job is done, the hirer rates each worker (the API also
   accepts a worker's review of the hirer, but the app does not offer it yet). Disputes go to an
   administrator.

Holding only prepaid commission, never money moving between users, keeps the regulatory surface
small; confirm the licensing structure with an Uzbek fintech lawyer before launch (see
`backend/README.md`).

## Architecture

- **Client:** one Flutter codebase for both roles, compiled to native code for the budget
  Android phones common among workers. REST with JSON Web Tokens, plus a WebSocket for chat and
  live updates.
- **Backend:** Django split into domain apps (accounts, jobs, wallet, reviews, chat, disputes,
  notifications) over PostgreSQL, with Redis as the WebSocket channel layer.
- **Ledger:** every wallet change goes through one service that locks the wallet row, applies a
  pure arithmetic module and writes an immutable ledger entry with a unique reference. A retried
  request with the same reference returns the existing entry instead of charging again.
- **External services** behind configuration switches: myID (identity), Click and Payme
  (top-up), Firebase Cloud Messaging (push).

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

Mobile, with the backend running:

```bash
cd mobile
flutter pub get
flutter run
```

For a release APK that talks to the live API, see
[docs/usability-test/PROTOCOL.md](docs/usability-test/PROTOCOL.md) (section 3) for the exact build.

Do not run `flutter create .`: it regenerates and reverts the committed platform config. For
physical devices see [GETTING_STARTED.md](GETTING_STARTED.md) and
[docs/IPHONE_TESTING.md](docs/IPHONE_TESTING.md). Tests and details: `backend/README.md` and
`mobile/README.md`.

## Before launch

- Real myID OAuth, Click and Payme signing with verified callbacks, Firebase push on iOS (needs
  a paid Apple developer account).
- Redis channel layer in production and a scheduled job that calls
  `jobs.services.run_auto_confirmations` about every 15 minutes.
- A legal opinion on the prepaid wallet, a production server in Uzbekistan for personal data,
  and a security review.
