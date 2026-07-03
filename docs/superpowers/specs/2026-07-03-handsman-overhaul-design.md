# Handsman Overhaul — Design

**Date:** 2026-07-03
**Status:** Approved by owner (sections 1–3 approved in brainstorming session)
**Scope:** Full product overhaul of the Flutter app + supporting backend work: premium visual redesign, reliable push notifications, chat v2, MyID integration, business-logic hardening, low-end-device performance, and making the app runnable on the owner's iPhone.

## 1. Goals

1. A premium "wow" design: dual-personality theme (light = soft iOS-style glass, dark = midnight-aurora neon glass), iOS-style animations, branded loaders, glass effects used within a strict performance budget.
2. Push notifications that reliably arrive when the app is foregrounded, backgrounded, or killed (Android fully; iOS in-app realtime now, APNs push deferred until a paid Apple Developer membership exists).
3. A modern chat: images, read receipts, typing indicator, conversation inbox, reconnection with no message loss, optimistic send.
4. Business-logic hardening: close the critical security holes, make the documented rules actually run (auto-confirmation, disputes, MyID gate), add the missing review/rating flow.
5. Real MyID (myid.uz) integration architecture, testable in stub/sandbox mode today, production-ready when credentials arrive.
6. Fast on low-end Android phones: instant-feeling cold start, no UI-thread jank, bounded memory, blur budget.
7. The owner can install and test the app on a physical iPhone from this Mac with a free Apple ID.

## Non-goals (this overhaul)

- Payments go-live (needs Click/Payme merchant keys — seam is built and secured, callback stays disabled until keys are configured).
- iOS push go-live (needs paid Apple Developer Program; all client/backend code is written APNs-ready).
- MyID production verification (needs a signed myid.uz agreement; `stub` and `sandbox` modes ship now).
- Production deployment infrastructure (Redis/daphne/nginx are prepared and documented, not deployed).
- Web/desktop targets beyond "don't break".

## Owner constraints (confirmed)

- No Firebase project yet → will be created together during the notifications phase (free).
- No paid Apple Developer account → free-Apple-ID signing for device installs; push on iOS deferred.
- No MyID contract, no Click/Payme merchant keys → integration seams built, gated by env config.
- Target market: budget Android phones in Uzbekistan; default language Uzbek.

## 2. Design system (Flutter)

### 2.1 Theme tokens

One semantic token set (`AppTokens` ThemeExtension), two modes:

- **Light — "Soft glass" (direction C):** page background `#EEF2F6`; white/frosted cards (`rgba(255,255,255,0.85)` on hairline `#E3E8EF` borders); primary `#2D7FF9`; text `#0F1720` / secondary `#7A8698`; success/teal, amber, red status ramps.
- **Dark — "Midnight aurora" (direction B):** page background gradient `#0E0B24 → #231655 → #0B0A1C`; glass cards `rgba(255,255,255,0.07–0.12)` with `rgba(255,255,255,0.12–0.22)` borders; primary `#7C5CFF`; secondary accent cyan `#4FD1FF`; light text with alpha steps.
- Semantic tokens (not raw colors) everywhere: `surface`, `surfaceGlass`, `primary`, `accent`, `textPrimary/Secondary/Muted`, `border`, per-status colors. Every hard-coded `Colors.*` in screens is replaced (this is what currently breaks dark mode).
- One shared **status color map** for job statuses (today `job_card.dart` and `job_detail_screen.dart` contradict each other).
- Theme switch animates (AnimatedTheme / implicit lerp), persisted as today via ThemeProvider but stored in fast prefs (see §8).

### 2.2 Typography & brand

- **Manrope** (Latin + Cyrillic) bundled as an asset font — full uz/ru/en coverage, no runtime font fetch. Centralized `TextTheme` hierarchy (display/headline/title/body/label); screens stop declaring ad-hoc inline sizes.
- New logo mark + app icon; native splash via `flutter_native_splash` matching both modes.
- Emoji iconography (⭐, flags) replaced with icon-font/SVG icons.

### 2.3 Component library (`lib/ui/`)

GlassCard (blurred only on static hero surfaces; scrolling lists use translucent fills — see §2.5), primary/secondary buttons with pressed scale, text fields (validation, `+998` phone mask formatter, password visibility toggle, autofill hints), status chip, skeleton/shimmer loaders per list type, branded pulse loader, top-drop glass in-app banner (replaces SnackBar hack; keeps "View" deep-link; no longer clears unrelated snackbars), empty states with illustration + CTA, confirmation dialog (required for Cancel job / Rescind offer), avatar, rating stars, day-tile, bottom-sheet scaffolding.

### 2.4 Motion

- `PageTransitionsTheme` with iOS-style (Cupertino/fade-through) transitions — existing `Navigator.push` call sites keep working.
- Hero transitions job card → job detail; AnimatedSwitcher for state swaps; staggered list entrance (first page only); count-up animation on wallet balance; haptics (`HapticFeedback.lightImpact`) on primary actions.
- Rule: animate only `transform`/`opacity`; no layout-thrash animations.

### 2.5 Performance budget (low-end devices)

- `BackdropFilter` allowed only on: nav bar pill, app bar, hero balance card, banners — never per-item in scrolling lists (translucent solid fills there).
- 60fps target on a mid-2010s device profile; verify with DevTools frame timings on the slowest available emulator profile.
- `const` constructors, `RepaintBoundary` where measured useful, `cached_network_image` for remote images.

## 3. Navigation & screens

### 3.1 Tabs

- **Worker:** Ish topish (feed) / Faol (active) / Chat (inbox) / Hamyon (wallet) / Profil.
- **Hirer:** E'lonlarim (my postings: posted+offers) / Faol (attached/in-progress) / Chat (inbox) / Profil, plus "E'lon berish" FAB.
- Fixes the current duplicate-tab bug for hirers (`home_screen.dart:44-46`).
- Bottom nav: glass pill with selected-icon variants.

### 3.2 Screens (all restyled; logic preserved)

Login, Register (redesigned onboarding feel), Feed, JobDetail (792-line file decomposed into section components; all role/status branches preserved exactly — apply → applicants → offer/rescind/accept/decline → attach → start → per-day proof/confirm → cancel), PostJob, Wallet (top-up opens payment URL via `url_launcher` instead of dead SnackBar), Profile, Settings, Notifications, Chat, WorkerHistory.

**New screens:** Chat Inbox; Review flow (post-completion rating modal for both parties — backend `reviews/` exists, UI is missing entirely); MyID verification screen.

### 3.3 Preserved plumbing

Realtime event subscriptions that reload feed/my-jobs/job-detail; `navigatorKey`/`scaffoldMessengerKey` deep-linking (`/job` route) extended with `/chat/<conversationId>`; IndexedStack tab-state retention.

## 4. Localization

- Migrate hand-rolled `core/l10n.dart` map to `flutter gen-l10n` (ARB files), wired into `MaterialApp.localizationsDelegates`/`supportedLocales` so framework widgets localize too.
- Full coverage uz (default) / ru / en — every currently hard-coded English string keyed; plural rules per locale; `formatSom` becomes locale-aware (digit grouping + "so'm"/"сум" label).

## 5. Client core hardening (`lib/core/`)

- **ApiClient:** per-request timeouts (~15s); typed `ApiException` hierarchy (network / server / validation with DRF field-error parsing); guard `jsonDecode` of non-JSON error bodies; route `uploadFiles` through the same 401-refresh path; single-flight refresh (Completer) that also persists rotated refresh tokens; auth-invalidation stream that AuthProvider listens to (dead session → real logout + teardown of WS/push/polling in one place).
- **ReconnectingSocket base** (shared by user socket and chat socket): capped exponential backoff with jitter, heartbeat with **pong watchdog** (force-reconnect on silence), token refresh before reconnect, resync callback on reconnect, connection-state stream for UI ("ulanmoqda…" pill).
- **App lifecycle:** `WidgetsBindingObserver` — on pause: stop polling, optionally close sockets; on resume: reconnect + refresh unread + reload visible data. Realtime bootstrap moves out of `HomeScreen.build` into auth-state-driven wiring.
- **Providers:** keep Provider/ChangeNotifier (no framework migration); standardize private fields + getters, `try/finally` in every loader, per-collection loading/error state (fixes `_MyJobsTab` false-empty and Wallet fake-zero), `copyWith` on models.
- **WS auth:** JWT moves out of the URL query string into a first-frame auth message (backend middleware updated in step); mid-connection expiry → server closes 4401 → client refreshes and reconnects.

## 6. Notifications

### 6.1 Client

- Firebase project created with the owner (free); `flutterfire configure` generates `firebase_options.dart` + `google-services.json`; Android Gradle wired for the google-services plugin (AGP 9-compatible versions).
- Top-level `FirebaseMessaging.onBackgroundMessage` handler; `flutter_local_notifications` for foreground display; Android notification channels: `chat`, `offers`, `job_status` (user-controllable); `POST_NOTIFICATIONS` runtime permission flow with denied-state UX; iOS `getAPNSToken` awaited before `getToken` (code ready; inert until paid account).
- Deep links by kind: chat push → `/chat/<conversationId>`, offer/job push → `/job/<id>`; payload carries notification id so read state reconciles.
- Single dedup point (by notification id) merging WS banner + FCM foreground message — no more double banners.
- Device token lifecycle: backend unregister endpoint called on logout **before** token clearing.

### 6.2 Backend

- FCM send moved off the request path: dispatch via `transaction.on_commit` → bounded ThreadPoolExecutor with retry/backoff and 500-token chunking (Celery documented as the production upgrade path; an outbox table is a noted future option, not built now).
- Payload correctness: `APNSConfig` (alert/badge/sound) prepared; Android channel id per kind; `collapse_key`/thread-id per conversation so an active chat produces one updating push, not N; data payload includes notification id + deep-link route.
- Dead-token pruning narrowed to `UnregisteredError` only; unregister endpoint added.
- Channel layer: `channels-redis` enabled via env (`CHANNEL_BACKEND=redis|memory`, default memory for local dev) — required for any multi-process deployment.
- Reconnect recovery: on WS connect the user consumer sends a snapshot frame (unread count + latest notification id); client fetches deltas since its last-seen id. Server-authoritative unread everywhere (client stops guessing +1/−1).
- Notifications list: cursor pagination + infinite scroll; composite index on `Notification(user, read_at)`; chat messages stop writing a Notification row per message — the chat badge derives from per-conversation unread counts.

## 7. Chat v2

### 7.1 Protocol

- Typed event envelope on the chat socket: `{type: message|typing|read|ack|error, ...}` (current bare-dict broadcast can't evolve).
- Client-generated temp id on every send → server ack maps temp id → server id (idempotent send, no duplicates on retry); id-based dedup on receive.
- Sockets: `/ws/user/` stays always-on (notifications + inbox updates carry `conversation_id`); `/ws/chat/<id>/` connects while a conversation is open. Both use the ReconnectingSocket base; on chat reconnect the client backfills messages since the last known id.

### 7.2 Features

- Optimistic send: pending (clock) → sent (check) → read (double check); failed → tap-to-retry; input text never lost.
- Read receipts: explicit read events for message-id ranges (replaces the wrong-ended GET side effect); mark-read on conversation open/visibility; per-conversation unread counts annotated on the conversation list endpoint (replaces the all-messages prefetch).
- Typing indicator: throttled ephemeral frames, not persisted.
- Images: attach from camera/gallery, client-side downscale/compress before upload, upload via ApiClient multipart path; `Message` gains `kind` + attachment fields; production media-serving path documented (nginx/S3) — dev keeps Django static serving.
- History: cursor pagination newest-first, load-older on scroll (fixes the oldest-20-only bug); timestamps, day separators, sender avatars; composite index on `Message(conversation, read_at)`.
- Inbox screen: all conversations, last message preview, time, unread badge, realtime updates via user socket.
- Banner/badge suppression while the target conversation is on screen.
- Chat pagination ordering fixed server-side (`-created_at` cursor).

## 8. Performance (cold start & runtime)

- Snapshot cache (JSON files in app support dir) for feed/categories/wallet/notifications/conversations: paint instantly from cache, refresh in background (stale-while-revalidate).
- Theme/locale prefs move from FlutterSecureStorage to `SharedPreferences`, read before `runApp` — kills the theme/locale flash and slow Keystore reads (secure storage stays for JWTs only).
- `jsonDecode` + model mapping for large lists via `compute()` (off UI isolate).
- Image handling: downscale/compress before upload (`image_picker` size limits + compression), fixing the multi-MB `readAsBytes` OOM risk; `cached_network_image` for display.
- All new dependencies pinned to AGP 9 / Kotlin 2.3 / Flutter 3.44-compatible versions.

## 9. MyID integration

- `accounts/myid.py` service client: OAuth2 authorization-code exchange + profile fetch, mapped into `MyIDVerification.mark_verified`; settings-injected so tests/dev use a fake provider.
- `MYID_MODE = stub | sandbox | production` (env). `stub` (default, dev): current behavior but **explicitly gated** — refuses to run when `DEBUG=False`. `sandbox`/`production`: real HTTP client with `MYID_CLIENT_ID/SECRET/BASE_URL/REDIRECT_URI` from env.
- State machine: `PENDING → VERIFIED | FAILED(reason)`, re-attempts allowed, attempt audit fields (`failure_reason`, `provider_reference`); partial unique constraint on `pinfl` where status=verified (one real identity = one account).
- `MYID_REQUIRED` flag: when true, unverified workers cannot accept jobs/offers (enforced in `can_accept_job` and the accept flow — docs claim this today but code skips it).
- Flutter: MyID verification screen with pending/verified/failed states, entry from Profile; API contract stays `POST /api/accounts/me/verify-myid/` with a `code`, so the client is stable across stub→sandbox→production. (Native MyID SDK vs web-OAuth entry is decided when the contract is signed; the backend contract supports both.)

## 10. Auth & accounts hardening

- Phone normalization to E.164 (+998…) on register/login; `role` and `phone` become read-only via PATCH `/me/` (fixes the role-flip 500 hole and phone/username desync).
- Password validation via Django validators; DRF throttling on `/auth/*` and `/me/verify-myid/`; SimpleJWT rotation + blacklist, logout endpoint.
- Registration race: catch IntegrityError → 400.

## 11. Business-logic fixes (backend)

**Wallet/payments (critical):**
- Top-up callback: per-provider signature verification skeleton (Click/Payme spec), endpoint returns 503 unless provider keys are configured; idempotency re-keyed on `topup.pk`; callback amount validated against `TopUp.amount`; TopUp state machine with no resurrection of FAILED/CANCELLED; `provider_transaction_id` uniqueness fixed.
- `_apply` idempotency: re-check reference after wallet lock / catch IntegrityError → return existing entry.

**Jobs API (critical):** `JobViewSet` restricted (no generic PATCH/DELETE on jobs); creation routed through `services.post_job`; wallet/job domain exceptions mapped to 4xx via a DRF exception handler.

**Scheduler:** management command `run_periodic` (cron every ~5–15 min, documented in README): auto-confirmations (per-item error isolation), job-posting expiry (EXPIRED finally assigned), TopUp expiry, stale device-token prune.

**Disputes:** disputable-state validation; one open dispute per job (DB constraint); DISPUTED gates `confirm_day`, `run_auto_confirmations`, and `_complete_if_done`; resolution includes explicit per-day disposition (confirm/capture vs release) with helpers for "for worker"/"for hirer", then restores/advances job status; dispute open/resolve notifications to both parties.

**Races:** worker-level lock before the one-active-job check; `confirm_day` locks the parent Job; counters via `F()` expressions; `Job.worker` protected against profile deletion mid-job.

**Cancel policy (decided):** on cancel, days in `PROOF_UPLOADED` are **not** released — they remain awaiting hirer confirmation or auto-confirm at deadline; only `PENDING` days release. Closes the commission-dodging loophole.

**Day workflow:** future-dated days can't be submitted; re-submission doesn't silently reset the deadline; `apply` guards missing `daily_rate` (400, not 500).

**Reviews:** post-completion review prompts both parties (worker + hirer) in-app; review-received notification; rating recompute already exists.

## 12. Platform work (iOS / Android)

**iOS (goal: runs on the owner's iPhone via free Apple ID):**
- Bundle id `com.example.handsman` → `uz.handsman.app`; signing walkthrough (add Apple ID in Xcode, personal team, Developer Mode on the iPhone; 7-day re-sign cadence noted).
- `Info.plist`: `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription` (currently a guaranteed crash on proof upload), `NSLocalNetworkUsageDescription`, dev-only ATS exception (`NSAllowsArbitraryLoads` guarded to Debug configuration) for `http://<Mac-LAN-IP>:8000`.
- Push entitlements/`aps-environment` prepared but not enabled (paid account gate).
- Docs: run backend on `0.0.0.0:8000`, `flutter run --dart-define=API_BASE=http://<LAN-IP>:8000`; note the one-time multi-GB iOS platform download in Xcode; GETTING_STARTED updated (also removing the destructive `flutter create .` instruction).

**Android:**
- Main manifest gets `INTERNET` + `POST_NOTIFICATIONS` (release builds currently have **no network access at all**); dev network-security config for cleartext LAN/emulator hosts; `applicationId` → `uz.handsman.app`; explicit `minSdk 24` pin; release signing documented (debug keystore TODO flagged, real keystore is owner's step before store release).
- Release builds fail fast if `API_BASE` isn't provided (no silent localhost).

## 13. Testing & verification

- Backend: extend the existing test suite — top-up callback auth/idempotency/amount, dispute lifecycle gates and resolution money movement, cancel policy, race regressions (transactional tests), MyID state machine + duplicate-PINFL rejection, notification/chat protocol (consumer tests with channels testing utilities). All existing tests keep passing.
- Flutter: widget tests for design-system components and providers (replacing the placeholder test); `flutter analyze` clean.
- Manual verification each phase: Android emulator + the owner's iPhone; chat tested through airplane-mode toggles (no message loss); push tested app-killed on Android.

## 14. Phasing (approved order)

| Phase | Contents |
|-------|----------|
| A — Poydevor | Design tokens/theme, typography, component library, motion system; ApiClient + socket + lifecycle hardening; critical security fixes (wallet callback, jobs API); iPhone runability (bundle id, Info.plist, ATS, signing guide) |
| B — Ekranlar | All screens restyled on the new system; navigation/tab restructure; full uz/ru/en localization; confirm dialogs, form validation, empty/loading/error states |
| C — Notification | Firebase setup with owner; background/foreground push, channels, deep links; backend on_commit dispatch, collapse, Redis-ready channel layer, snapshot/delta resync, unregister endpoint |
| D — Chat v2 | Protocol envelope, acks, optimistic send; read receipts, typing, images; inbox; pagination; suppression rules |
| E — MyID | Provider client + modes, state machine, PINFL constraint, MYID_REQUIRED gate, verification UI; auth hardening (throttle, E.164, blacklist, read-only role/phone) |
| F — Logika va sayqal | Scheduler + expiry, disputes end-to-end, cancel policy, reviews flow, payments seam completion (keys-gated), performance cache/compute work, release config, final polish pass |

Each phase ends with tests green + a manual device check before the next begins.

## 15. Deferred items (external dependencies)

| Item | Unblocks | Needed from owner |
|------|----------|-------------------|
| Firebase project | Phase C live push (Android) | Create together (free, Google account) |
| Paid Apple Developer | iOS push (APNs) | $99/yr when ready |
| MyID contract | `sandbox`/`production` modes | Agreement with myid.uz → client_id/secret |
| Click/Payme keys | Live top-ups | Merchant accounts → signing keys |
| Redis + server | Production websockets/deploy | Hosting decision (documented, not blocking dev) |
