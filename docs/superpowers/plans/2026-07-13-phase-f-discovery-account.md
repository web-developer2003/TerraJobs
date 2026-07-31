# TerraJobs Phase F — Discovery + Account clusters

> subagent-driven-development on `master` (owner approved, all-Opus per owner). Owner items: #2 Offers tab, #3 active-tab status filter, #8 Find Work filters, #9 estimated budget; #6 notification settings, #7 phone change + forgot-password. Grounded on the Explore map 2026-07-13.

**Reality from the map:** backend mostly needs small additive endpoints/fields; most work is mobile. `JobApplication.OFFERED` already models offers; feed already filters category+city; phone is already writable via `PATCH /me/`. NEW backend pieces: `Job.estimated_budget` (migration), feed price/days/search/ordering + `status` honoring + `offered_to_me`, `NotificationPreference` (migration) + settings endpoint + mute gate, in-session change-password. **Blocked on external SMS provider (deferred, gated):** logged-out forgot-password + real phone OTP verification.

## LOCKED CONTRACTS
1. **estimated_budget**: `Job.estimated_budget = DecimalField(max_digits=12, decimal_places=2, null=True, blank=True)` (UZS, optional). Exposed as `estimated_budget` on JobCreate/List/Detail serializers; `post_job(...)` gains the kwarg; client sends it in postJob + parses + shows in JobCard + detail.
2. **Feed filters** on `GET /api/jobs/` (all optional, AND-combined, default still `status=POSTED`): `category` (id, exists), `city` (exists), `min_price`/`max_price` (on estimated_budget; rows with null budget are EXCLUDED only when a price bound is given), `days` (exact), `search` (title/description icontains), `ordering` in {`-created_at`(default),`created_at`,`estimated_budget`,`-estimated_budget`,`days`,`-days`}. Unknown ordering ignored.
3. **Status honoring**: `?mine=worker&status=<csv>` / `?mine=hirer&status=<csv>` filter the mine-list to those statuses (fixes the latent bug where the client's `status` param was ignored and active tabs got ALL jobs). Empty/absent status = today's behavior.
4. **Offered-to-me**: `GET /api/jobs/?offered_to_me=1` → jobs where the requesting worker has a `JobApplication` with status `OFFERED`. Worker-only; ignored for hirers.
5. **Notification prefs**: `GET/PATCH /api/me/notification-settings/` → `{"chat":bool,"offers":bool,"job_status":bool}` (default all True). `notifications.services.push()` (or notify_* seam) SKIPS FCM send for a kind whose `_channel_for_kind(kind)` category is muted for the recipient (the in-app Notification row + WS still write so history is intact; only the OS push is suppressed). Client reads/writes via a NotificationSettingsProvider.
6. **Change password**: `POST /api/me/change-password/` body `{"current_password","new_password"}`, auth required → 200 on success (password updated, tokens NOT invalidated), 400 if current is wrong or new fails validation.
7. **Phone change**: reuse the already-writable `PATCH /api/me/ {"phone"}` (unique-enforced → 400 on collision); mobile gates it behind a current-password re-prompt (client-side UX). **Forgot-password (logged out)** + phone OTP are SMS-gated: ship a mobile "Forgot password?" entry that clearly states it needs SMS setup (no fake success), backend not wired until an SMS provider + creds exist.

## Tasks
Backend (file-disjoint → parallel):
- **GB1 (jobs)**: estimated_budget field+migration+serializers+post_job; feed filters (price/days/search/ordering); honor `status` for mine; `offered_to_me` list. + tests.
- **GB2 (notifications)**: NotificationPreference model+migration, `GET/PATCH /api/me/notification-settings/`, mute gate in push(). + tests.
- **GB3 (accounts)**: `POST /api/me/change-password/`. + tests.

Mobile (mostly sequential — shared home_screen/jobs_provider/ARBs):
- **GM1 (#2)** Offers tab: worker nav tab + `JobsProvider.loadOffers` (GET `?offered_to_me=1`) reusing the offer card + accept/decline.
- **GM2 (#9)** budget: post-job form field + Job parse + JobCard/detail display.
- **GM3 (#8)** Find Work filters UI (price range + category + days + search) wired to `loadFeed`.
- **GM4 (#3)** active-tab status filter chips → `loadMyJobsActive(status=...)`.
- **GM5 (#6)** notification settings section (per-category switches) + provider.
- **GM6 (#7)** phone-change UI (PATCH /me/, password re-prompt) + change-password screen + a clearly-gated "Forgot password?" entry.

**Order:** GB1+GB2+GB3 parallel → GM2 (budget, unblocks price filter) → GM1, GM3, GM4 (jobs/feed UI) → GM5, GM6 (settings/account). Per-task implement→review; ARB ×3 real uz/ru; analyze+test green; scoped commits. Opus-Workflow block review at the end + final rebuild.
