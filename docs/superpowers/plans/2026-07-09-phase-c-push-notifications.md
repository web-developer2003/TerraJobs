# TerraJobs Phase C — Push Notifications Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development. Steps use checkbox (`- [ ]`) syntax.

**Spec:** `docs/superpowers/specs/2026-07-03-terrajobs-overhaul-design.md` §6 (Notifications), §15 (deferred items)
**Builds on:** Phase A + B complete on master (291 tests). Firebase already CONNECTED (commit eb212e7): `firebase_options.dart`, `google-services.json`, `GoogleService-Info.plist`, google-services Gradle plugin, iOS plist in Xcode project. firebase-admin 7.5.0 installed in backend `.venv`. Redis installed + running locally (`redis-cli ping` → PONG) at `redis://localhost:6379`.

**Goal:** Reliable push delivery — foreground, background, and killed (Android fully; iOS APNs code-ready but inert until a paid Apple Developer account). Off-request-path FCM dispatch with retry, correct payloads/channels/collapse, device-token lifecycle, Redis-ready channel layer, reconnect delta-resync, server-authoritative unread, and chat badge from per-conversation counts.

## Global Constraints

- **New deps (only these):** client — `flutter_local_notifications` (resolved against Flutter 3.44 / AGP 9.0.1 / Kotlin 2.3.20); backend — `channels-redis>=4.2,<5.0` (uncomment in requirements). firebase-admin already present. No others without noting.
- Real FCM send stays GATED on `FIREBASE_CREDENTIALS` env (unset today → `_send_fcm` no-ops); tests use an injectable fake sendable, never hitting Google. Real Android push requires the owner to drop a Firebase service-account JSON later (single `.env` line) — code ships ready.
- iOS APNs / entitlements are documented but NOT wired live (would break free-Apple-ID signing); `flutter build ios --no-codesign` must keep succeeding.
- `flutter analyze` clean + full `flutter test` green after EVERY client task; backend `.venv/bin/python manage.py test` green after every backend task. One commit per task; scoped `git add` (never -A). ARB strings (if any) appended x3 real uz/ru + `flutter gen-l10n`.
- Test commands: client `cd mobile && flutter test <path>`; backend (from `backend/`) `.venv/bin/python manage.py test <dotted.path> -v 2`. NEVER `flutter create .`.
- Environment note: the backend `.venv` `pip` shebang is stale (repo moved) — use `.venv/bin/python -m pip`, not `.venv/bin/pip`. Repo root is now `/Users/machouse/Projects/terrajobs`.

## LOCKED CROSS-WORKSTREAM CONTRACTS (controller-reconciled — these OVERRIDE any divergent wording inside individual task sections)

1. **Device unregister endpoint** = `POST /api/devices/unregister/`, body `{"token": "<fcm-token>"}`, auth required, idempotent (unknown token → 204), scoped to `filter(token=token, user=request.user)`.
   - The existing register route is `devices/register/` inside `notifications/urls.py`, which is mounted at `api/` → full path `/api/devices/register/`. Unregister MUST mirror this: add `devices/unregister/` to `notifications/urls.py` → `/api/devices/unregister/`.
   - Client `ApiClient` base already prepends `/api`, so the client posts to `/devices/unregister/`. (C10 backend, C6 client. Ignore C10's draft text saying `/api/notifications/devices/unregister/` — that path segment does not exist.)

2. **FCM data payload key names** (C8 emits, C4 consumes). Use `type` (NOT `kind`) as the event-kind key, matching the existing WS frame key and the Phase A client reader — do NOT rename to `kind`:
   ```
   data = {
     "type": "<kind>",          # chat | offer | offer_accepted | offer_declined | offer_rescinded | application | attached | day_submitted | day_confirmed
     "route": "<deep-link>",    # "/job/<id>" for job/offer/day kinds; "/chat/<conversation_id>" for chat
     "notification_id": "<id>", # the persisted Notification.id (omitted for chat per C11 — client tolerates absence)
     "job_id": "<id>",          # when applicable
     "conversation_id": "<id>", # chat only
   }
   ```
   - C8 must therefore keep the wire key `type` (its draft says "map type→kind" — DO NOT; keep `type`). It adds `route` + `notification_id` (closing the Phase-A gap where `push()` never included the id). Client C4 routes on `route` first, falling back to `type`.
   - Android `channel_id` per kind: chat→`chat`, offer-family (offer/offer_accepted/offer_declined/offer_rescinded/application/attached)→`offers`, day_*→`job_status`. Chat `collapse_key`/tag = `chat_<conversation_id>`.

3. **WS `ws/user/` connect frame:** the current `{"type":"connected"}` greeting is REPLACED by the snapshot frame `{"type":"snapshot","unread":<int>,"latest_id":<int|null>}` (C13). Client resync (C14) reads `latest_id` and fetches deltas via `since_id` instead of a blind full reload.

4. **Notifications list endpoint shape** (C14/C15): becomes `{"results":[...],"has_more":<bool>}` (custom, `pagination_class=None`), ordered `-id`, supporting `?since_id=<id>` (newer, wins if both) and `?before_id=<id>` (older, infinite scroll). Mark-read / read-all responses also return `"unread":<fresh count>`. The client's `NotificationsProvider` list parser must be updated in the SAME task that changes the shape (C15) — do not leave the old DRF `{count,next,previous,results}` parser mismatched.

5. **C11 ↔ C16 chat coordination:** C11 stops writing a `Notification` row per chat message and stops the `ws/user/` broadcast for chat; C16 supplies the chat badge independently off `Message.read_at` (per-conversation `unread_count` on `GET /api/conversations/` + `GET /api/conversations/unread-count/` → `{"unread":<int>}`). No ordering dependency, but land C11 and C16 in the same block; until both land, a new chat message may double-signal (harmless).

## Execution order & blocks

Strictly numeric C1 → C16. Backend-send (C7–C11) and realtime/read-model (C12–C16) are independent of client (C1–C6) EXCEPT the locked contracts above; execute in number order for a clean review cadence. Suggested review blocks: **C1–C6 client push · C7–C11 backend send · C12–C16 realtime + read-model.**

- C8 (payload+notification_id) should land before C4's read-reconciliation is meaningfully testable end-to-end, but C4 degrades safely without it — no hard ordering needed within the plan; the per-task tests use fakes on both sides.
- After C12, backend tests may run with `CHANNEL_BACKEND=memory` (default) so CI without Redis stays green; the Redis path is verified in C12's dedicated test with the local Redis.

## Task index

| # | Task | Area |
|---|------|------|
| C1 | Firebase bootstrap (real options) + background handler | Client |
| C2 | flutter_local_notifications — channels, kind routing, dedup | Client |
| C3 | POST_NOTIFICATIONS runtime permission + denied hint | Client |
| C4 | Deep-link by kind (chat→conversation, else→job) | Client |
| C5 | iOS APNs readiness (inert until paid) | Client |
| C6 | Device token lifecycle on logout (unregister then clear) | Client |
| C7 | FCM send off request path — on_commit + executor + retry/chunk | Backend send |
| C8 | FCM payload correctness — data/channel/collapse/APNS | Backend send |
| C9 | Dead-token pruning tightened to UnregisteredError | Backend send |
| C10 | Device unregister endpoint (locked contract) | Backend send |
| C11 | Chat volume — collapsing push, no row per message | Backend send |
| C12 | Redis channel layer via env | Realtime |
| C13 | Connect-time snapshot frame | Realtime |
| C14 | Missed-event delta recovery (since_id) + client resync | Realtime |
| C15 | Cursor pagination + server-authoritative unread + index | Realtime |
| C16 | Chat badge from per-conversation unread | Realtime |

---
# Phase C — Workstream 1: Client Push (Tasks C1–C6)

Scope: `mobile/` client only. Firebase is already connected (`mobile/lib/firebase_options.dart`,
`google-services.json`, `GoogleService-Info.plist`, Gradle/Xcode wiring — Phase A). This workstream
makes the client actually use `DefaultFirebaseOptions`, adds local-notification display + channels,
runtime permission handling, kind-based deep links, iOS APNs readiness, and device-token unregister
on logout. It does **not** touch `backend/` — see "Backend contract assumed" at the end of each task
that needs one, and the consolidated list at the bottom of this file.

Conventions used throughout: `cd mobile && flutter test <path>` per step; `flutter analyze` clean and
full `flutter test` green at the end of every task; one commit per task with a scoped `git add`.

---

### Task C1: Firebase bootstrap with real options + background handler registration

Today `PushService.start()` calls `Firebase.initializeApp()` with **no** `options:` (relies on native
auto-config from `google-services.json`/`GoogleService-Info.plist`, which is fragile — especially on
iOS free-signing builds). There is also no `FirebaseMessaging.onBackgroundMessage` handler registered
anywhere, so FCM data-only messages delivered while the app is backgrounded/killed are silently
dropped (messages that carry a `notification` block are still auto-displayed by the OS regardless —
that keeps working either way).

**Files:**
- `mobile/lib/main.dart` (modify — early Firebase init + background handler registration)
- `mobile/lib/core/push.dart` (modify — explicit options, idempotent init guard, top-level background
  handler stub)

**Interfaces:**
- Consumes: `DefaultFirebaseOptions.currentPlatform` (`mobile/lib/firebase_options.dart`, existing,
  unchanged).
- Produces: top-level `Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message)` in
  `mobile/lib/core/push.dart`, registered via
  `FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler)` in `main()` before
  `runApp`. Body is a stub in this task (Firebase re-init + debug log only) — Task C2 extends it with
  kind-routed local-notification display for pure data messages.

TDD does not apply cleanly here (background-isolate registration and native init can't be exercised in
`flutter test`); every step below closes with a VERIFICATION instead of a red/green test pair. The one
regression risk (a duplicate-Firebase-app exception if both `main()` and `PushService.start()`
initialize the default app) is closed by an explicit guard in step 2.

- [ ] **Step 1 — register the background handler before `runApp`, with a graceful-degradation guard.**
  Edit `mobile/lib/main.dart`:
  - Change `void main() {` to `Future<void> main() async {`.
  - Add imports: `import 'package:firebase_core/firebase_core.dart';`,
    `import 'package:firebase_messaging/firebase_messaging.dart';`, `import 'core/push.dart';`,
    `import 'firebase_options.dart';`, `import 'package:flutter/foundation.dart';`.
  - Immediately after `WidgetsFlutterBinding.ensureInitialized();`, insert:
    ```dart
    // Must run before runApp so a killed-app FCM data message can still be
    // caught by the background isolate. Wrapped in try/catch so a device
    // without Play Services (or a misconfigured Firebase project) never
    // blocks app boot — PushService.start() degrades the same way.
    if (!kIsWeb) {
      try {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      } catch (e) {
        if (kDebugMode) debugPrint('[Push] Firebase bootstrap failed: $e');
      }
    }
    ```
  - VERIFICATION: `grep -n "FirebaseMessaging.onBackgroundMessage" mobile/lib/main.dart` shows the call
    sits between `ensureInitialized()` and `runApp(`. `cd mobile && flutter analyze` clean (no unused
    import, no missing-await lints).

- [ ] **Step 2 — real options in `PushService`, idempotent against the new main.dart init.**
  Edit `mobile/lib/core/push.dart`:
  - Add `import '../firebase_options.dart';`.
  - Replace:
    ```dart
    await Firebase.initializeApp();
    ```
    with:
    ```dart
    // main.dart already initializes the default app before runApp (needed so
    // the background handler can register early) — guard against
    // re-initializing it here, which firebase_core throws on
    // ([core/duplicate-app]). Keeping this call also means PushService still
    // self-initializes correctly if ever used from an entry point that
    // skipped main.dart's early init (e.g. a future test harness).
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    }
    ```
  - VERIFICATION: `cd mobile && flutter analyze` clean.

- [ ] **Step 3 — top-level background handler stub, `@pragma('vm:entry-point')`-annotated.**
  Edit `mobile/lib/core/push.dart` — add below the imports, above `class PushService`:
    ```dart
    /// Handles FCM messages that arrive while the app is backgrounded or fully
    /// killed. Runs in its own background isolate — no widget tree, no
    /// Provider context, no [navigatorKey] — so only isolate-safe work belongs
    /// here. Messages that carry a `notification` block are already
    /// auto-displayed by the OS; this only needs to act on pure data messages.
    ///
    /// MUST stay a top-level (or static) function annotated
    /// `@pragma('vm:entry-point')` — otherwise Flutter's release-build
    /// tree-shaker can strip it and the native side silently fails to find it
    /// by name (a classic, hard-to-diagnose "background push just doesn't
    /// work in release" bug).
    ///
    /// Local-notification display for kind-routed data-only messages is added
    /// in Task C2 (needs `PushChannels` + `LocalNotifications`, introduced
    /// there); this stub only proves the registration wires up correctly.
    @pragma('vm:entry-point')
    Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      }
      if (kDebugMode) {
        debugPrint(
          '[Push] background message ${message.messageId}: data=${message.data}',
        );
      }
    }
    ```
  - VERIFICATION: `grep -n "@pragma('vm:entry-point')" mobile/lib/core/push.dart` shows it directly
    above `firebaseMessagingBackgroundHandler`. `cd mobile && flutter analyze` clean.

- [ ] **Step 4 — device boot + build verification (no unit test covers native init/background
  isolates).**
  - `cd mobile && flutter analyze` → clean.
  - `cd mobile && flutter build apk --debug` → succeeds (proves the Android manifest merge for
    firebase_messaging's own background-service entries still resolves, and that the Kotlin/AGP 9
    toolchain compiles the new code path).
  - Manual/owner-verified (not part of this automated step, noted for the phase-end device check per
    spec §14): install the debug APK, force-stop the app, send a **data-only** test message via the
    Firebase console or `firebase-admin` — confirm `[Push] background message` appears in
    `adb logcat`. Real device push delivery is still inert until the backend workstream configures
    `FIREBASE_CREDENTIALS` (server-side; `backend/notifications/services.py` already no-ops
    gracefully without it) — this step only proves the client-side plumbing compiles and registers.
  - `cd mobile && flutter test` → full suite green (291 baseline + none added this task).

- [ ] **Step 5 — commit.**
  `git add mobile/lib/main.dart mobile/lib/core/push.dart` then commit:
  `feat(push): initialize Firebase with real options; register background handler`.

---

### Task C2: `flutter_local_notifications` — channels, kind routing, single dedup point

Backend `data` payloads already carry a `type` key on every push (`chat`, `application`, `attached`,
`offer`, `offer_accepted`, `offer_declined`, `offer_rescinded`, `day_submitted`, `day_confirmed` — see
`backend/notifications/services.py`'s `notify_*` helpers). Today's foreground handler
(`PushService._onForeground`) ignores `type` entirely and always shows the same generic `AppBanners`
in-app banner. This task adds three small pure/DI-friendly units — a kind→channel map, a session-level
dedup registry, and a `flutter_local_notifications` wrapper — then wires the foreground handler and the
Task-C1 background stub to use them.

**Design decision (single dedup point):** `AppBanners`'s existing dedup (`app_banner.dart`) is
intentionally narrow — "same id while *currently visible*" (see
`test/ui/components/app_banner_test.dart:34`, "dedups by id while the banner is visible"). It does not
protect against a WS banner that already **finished** its 4s auto-dismiss before a slightly-delayed FCM
foreground message for the same notification arrives. So a new, separate, session-scoped registry
(`NotificationDedup`) becomes the ONE place both surfaces consult *before* displaying anything:
`NotificationsProvider._showBanner` (WS path, unchanged surface: `AppBanners`) and
`PushService._onForeground` (FCM path). Whichever claims a given notification id **first** gets to
display; the other is a no-op. Within `_onForeground`, kind-mapped messages (the normal case — every
current backend event carries `type`) render as a **local system notification** on the mapped channel;
kind-less messages fall back to the pre-existing `AppBanners` banner (keeps `push_test.dart`'s four
existing tests passing unchanged — they exercise `showForegroundBanner` directly, which is untouched).

**Files:**
- `mobile/lib/core/push_channels.dart` (new — pure kind→channel map)
- `mobile/lib/core/notification_dedup.dart` (new — session-scoped id-claim registry)
- `mobile/lib/core/local_notifications.dart` (new — `flutter_local_notifications` wrapper)
- `mobile/lib/core/push.dart` (modify — wire dedup + channel routing into `_onForeground` and the
  Task-C1 background handler; `LocalNotifications.init()` call in `start()`)
- `mobile/lib/providers/notifications_provider.dart` (modify — `_showBanner` consults the same dedup)
- `mobile/pubspec.yaml` (modify — new dependency)
- Tests: `mobile/test/core/push_channels_test.dart` (new), `mobile/test/core/notification_dedup_test.dart`
  (new), `mobile/test/core/push_test.dart` (extend — routing decision), `mobile/test/providers/notifications_provider_test.dart`
  (extend — WS path claims before banner)

**Interfaces:**
- Produces: `PushChannels.forKind(String? kind) -> String?` (returns `'chat'`, `'offers'`,
  `'job_status'`, or `null` for unmapped/absent kinds).
- Produces: `NotificationDedup.claim(String? id) -> bool` (true = caller may display, and the id is now
  recorded for the rest of the app session; false = already claimed, caller must skip; `null` id is
  always claimable — can't be deduped, matches today's `id ?? n.title` fallback behaviour).
- Produces: `LocalNotifications` — `Future<void> init({void Function(String? payload)? onTap})`,
  `Future<void> show({required String channelId, required String title, String? body, String?
  payload})`. Constructor takes an optional injected `FlutterLocalNotificationsPlugin` for tests.
- Consumes (from `PushService`): `RemoteMessage.data['type']` (kind), same key `AppNotification.kind`
  already reads server-side data by (`data['type']`, see `mobile/lib/models/notification.dart:19`) —
  keeps one naming convention client + server + FCM payload.
- New dependency: `flutter_local_notifications` (added via `flutter pub add`, version resolved by pub
  at implementation time against the pinned Flutter 3.44 / AGP 9.0.1 / Kotlin 2.3.20 toolchain already
  in `mobile/android`).

- [ ] **Step 1 — add the dependency.**
  Run: `cd mobile && flutter pub add flutter_local_notifications`.
  VERIFICATION: `mobile/pubspec.yaml` gained a `flutter_local_notifications: ^<resolved>` line;
  `cd mobile && flutter pub get` exits 0; `cd mobile && flutter analyze` clean (no version-conflict
  errors against `firebase_core`/`firebase_messaging`'s transitive plugin registrant).

- [ ] **Step 2 — failing test: kind→channel map.**
  Write `mobile/test/core/push_channels_test.dart`:
    ```dart
    import 'package:flutter_test/flutter_test.dart';
    import 'package:terrajobs/core/push_channels.dart';

    void main() {
      test('chat kinds map to the chat channel', () {
        expect(PushChannels.forKind('chat'), 'chat');
      });

      test('offer kinds map to the offers channel', () {
        expect(PushChannels.forKind('offer'), 'offers');
        expect(PushChannels.forKind('offer_accepted'), 'offers');
        expect(PushChannels.forKind('offer_declined'), 'offers');
        expect(PushChannels.forKind('offer_rescinded'), 'offers');
      });

      test('job-progress kinds map to the job_status channel', () {
        expect(PushChannels.forKind('application'), 'job_status');
        expect(PushChannels.forKind('attached'), 'job_status');
        expect(PushChannels.forKind('day_submitted'), 'job_status');
        expect(PushChannels.forKind('day_confirmed'), 'job_status');
      });

      test('unknown or absent kind is unmapped', () {
        expect(PushChannels.forKind('some_future_kind'), isNull);
        expect(PushChannels.forKind(null), isNull);
      });
    }
    ```
  Run: `cd mobile && flutter test test/core/push_channels_test.dart` → **expected fail**
  (`Error: Not found: 'package:terrajobs/core/push_channels.dart'`).

- [ ] **Step 3 — implement `PushChannels`.**
  Write `mobile/lib/core/push_channels.dart`:
    ```dart
    /// Maps a notification's `data['type']` kind (the same key
    /// `AppNotification.kind` reads server-side, see
    /// `backend/notifications/services.py`'s `notify_*` helpers) to the
    /// Android notification channel it should be posted on (spec §6.1: chat /
    /// offers / job_status — user-controllable per-channel in system
    /// settings).
    class PushChannels {
      PushChannels._();

      static const String chat = 'chat';
      static const String offers = 'offers';
      static const String jobStatus = 'job_status';

      static const Map<String, String> _byKind = {
        'chat': chat,
        'offer': offers,
        'offer_accepted': offers,
        'offer_declined': offers,
        'offer_rescinded': offers,
        'application': jobStatus,
        'attached': jobStatus,
        'day_submitted': jobStatus,
        'day_confirmed': jobStatus,
      };

      /// Null for an absent/unrecognised kind — callers treat that as "fall
      /// back to the in-app banner" (Task C2) rather than guessing a channel.
      static String? forKind(String? kind) => kind == null ? null : _byKind[kind];
    }
    ```
  Run: `cd mobile && flutter test test/core/push_channels_test.dart` → **expected pass**.

- [ ] **Step 4 — failing test: dedup registry.**
  Write `mobile/test/core/notification_dedup_test.dart`:
    ```dart
    import 'package:flutter_test/flutter_test.dart';
    import 'package:terrajobs/core/notification_dedup.dart';

    void main() {
      setUp(NotificationDedup.resetForTest);

      test('first claim of an id succeeds', () {
        expect(NotificationDedup.claim('7'), isTrue);
      });

      test('repeat claim of the same id fails — single surface per event', () {
        expect(NotificationDedup.claim('7'), isTrue);
        expect(NotificationDedup.claim('7'), isFalse);
      });

      test('different ids are independent', () {
        expect(NotificationDedup.claim('7'), isTrue);
        expect(NotificationDedup.claim('8'), isTrue);
      });

      test('a null id is always claimable (cannot be deduped)', () {
        expect(NotificationDedup.claim(null), isTrue);
        expect(NotificationDedup.claim(null), isTrue);
      });
    }
    ```
  Run: `cd mobile && flutter test test/core/notification_dedup_test.dart` → **expected fail** (file not
  found).

- [ ] **Step 5 — implement `NotificationDedup`.**
  Write `mobile/lib/core/notification_dedup.dart`:
    ```dart
    import 'package:flutter/foundation.dart';

    /// Single dedup point (spec §6.1) for "has this notification id already
    /// been surfaced to the user this session, on ANY channel" — in-app
    /// banner (WS or FCM) or a local system notification. Both
    /// `NotificationsProvider._showBanner` and `PushService._onForeground`
    /// call [claim] before displaying anything; only the first caller for a
    /// given id wins.
    ///
    /// Deliberately separate from `AppBanners`'s own dedup, which only covers
    /// "same id while a banner is currently visible" — this one is
    /// session-lifetime, because a WS banner may already have auto-dismissed
    /// by the time a slightly-delayed FCM foreground message for the same
    /// notification arrives.
    class NotificationDedup {
      NotificationDedup._();

      /// Bounded so a very long session can't leak memory — 200 claimed ids
      /// covers many hours of normal notification volume; oldest entries are
      /// evicted first (insertion-ordered `LinkedHashSet`).
      static const int _maxEntries = 200;
      static final Set<String> _claimed = <String>{};

      /// Returns true (and remembers [id]) the first time a non-null id is
      /// claimed this session; false on every later claim of the same id. A
      /// null id can't be deduped and is always claimable.
      static bool claim(String? id) {
        if (id == null) return true;
        if (_claimed.contains(id)) return false;
        if (_claimed.length >= _maxEntries) {
          _claimed.remove(_claimed.first);
        }
        _claimed.add(id);
        return true;
      }

      @visibleForTesting
      static void resetForTest() => _claimed.clear();
    }
    ```
  Run: `cd mobile && flutter test test/core/notification_dedup_test.dart` → **expected pass**.

- [ ] **Step 6 — failing test: `LocalNotifications` channel creation + show, via an injected fake
  plugin.**
  Write `mobile/lib/core/local_notifications.dart` as an empty stub first (`class LocalNotifications
  {}`) so the test file resolves, then write
  `mobile/test/core/local_notifications_test.dart`:
    ```dart
    import 'package:flutter_local_notifications/flutter_local_notifications.dart';
    import 'package:flutter_test/flutter_test.dart';
    import 'package:terrajobs/core/local_notifications.dart';

    /// Records calls instead of touching a platform channel — real plugin
    /// method-channel calls throw MissingPluginException in `flutter test`.
    class _RecordingPlugin implements FlutterLocalNotificationsPlugin {
      final List<String> calls = [];
      final List<AndroidNotificationChannel> createdChannels = [];
      String? lastChannelId;
      String? lastTitle;
      String? lastBody;
      String? lastPayload;

      @override
      Future<bool?> initialize(
        InitializationSettings initializationSettings, {
        DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
        DidReceiveBackgroundNotificationResponseCallback?
            onDidReceiveBackgroundNotificationResponse,
      }) async {
        calls.add('initialize');
        return true;
      }

      @override
      Future<void> show(
        int id,
        String? title,
        String? body,
        NotificationDetails? notificationDetails, {
        String? payload,
      }) async {
        calls.add('show');
        lastTitle = title;
        lastBody = body;
        lastPayload = payload;
        lastChannelId = notificationDetails?.android?.channelId;
      }

      // Only the members LocalNotifications actually calls need real bodies;
      // everything else in the interface is unused by this wrapper.
      @override
      noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
    }

    void main() {
      test('show() forwards title/body/payload and the requested channel id',
          () async {
        final plugin = _RecordingPlugin();
        final local = LocalNotifications(plugin);
        await local.init();
        await local.show(
          channelId: 'offers',
          title: 'New offer',
          body: 'You got an offer',
          payload: '{"job_id":42}',
        );
        expect(plugin.calls, ['initialize', 'show']);
        expect(plugin.lastChannelId, 'offers');
        expect(plugin.lastTitle, 'New offer');
        expect(plugin.lastBody, 'You got an offer');
        expect(plugin.lastPayload, '{"job_id":42}');
      });

      test('init() is idempotent — a second call does not re-initialize',
          () async {
        final plugin = _RecordingPlugin();
        final local = LocalNotifications(plugin);
        await local.init();
        await local.init();
        expect(plugin.calls.where((c) => c == 'initialize').length, 1);
      });
    }
    ```
  Run: `cd mobile && flutter test test/core/local_notifications_test.dart` → **expected fail** (stub
  has no matching constructor/methods).

  Note: `FlutterLocalNotificationsPlugin` is a concrete class, not an interface, in the real package —
  `implements` on a concrete class is legal Dart (forces overriding every public member); the
  `noSuchMethod` fallback keeps the fake terse without pinning to every method signature the package
  ships, which is the established local pattern for narrow test fakes in this repo (compare
  `_ScriptedApi extends ApiClient` in `test/providers/notifications_provider_test.dart`, which overrides
  only what's exercised).

- [ ] **Step 7 — implement `LocalNotifications`.**
  Write `mobile/lib/core/local_notifications.dart`:
    ```dart
    import 'package:flutter/foundation.dart';
    import 'package:flutter_local_notifications/flutter_local_notifications.dart';

    import 'push_channels.dart';

    /// Thin wrapper around `flutter_local_notifications` so `PushService` and
    /// tests never touch the plugin singleton directly (mirrors how
    /// `ApiClient`/`RealtimeService` are constructor-injected elsewhere in
    /// this codebase).
    class LocalNotifications {
      LocalNotifications([FlutterLocalNotificationsPlugin? plugin])
          : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

      final FlutterLocalNotificationsPlugin _plugin;
      bool _initialized = false;

      static const List<AndroidNotificationChannel> _channels = [
        AndroidNotificationChannel(
          PushChannels.chat,
          'Chat',
          description: 'New messages',
          importance: Importance.high,
        ),
        AndroidNotificationChannel(
          PushChannels.offers,
          'Offers',
          description: 'New and updated job offers',
          importance: Importance.high,
        ),
        AndroidNotificationChannel(
          PushChannels.jobStatus,
          'Job status',
          description: 'Applications, attachments, and day confirmations',
          importance: Importance.defaultImportance,
        ),
      ];

      /// Creates the Android channels and wires the tap callback. Safe to call
      /// multiple times (no-ops after the first) and safe on platforms
      /// without the plugin registered — matches [PushService.start]'s
      /// graceful-degradation contract (a device without Play Services must
      /// never crash the app).
      Future<void> init({void Function(String? payload)? onTap}) async {
        if (_initialized) return;
        try {
          const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
          // Alert/badge/sound permission is requested once via
          // FirebaseMessaging.requestPermission (Task C3) — don't ask twice.
          const iosInit = DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          );
          await _plugin.initialize(
            const InitializationSettings(android: androidInit, iOS: iosInit),
            onDidReceiveNotificationResponse: (response) =>
                onTap?.call(response.payload),
          );
          final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
          for (final channel in _channels) {
            await androidPlugin?.createNotificationChannel(channel);
          }
          _initialized = true;
        } catch (e) {
          if (kDebugMode) debugPrint('[Push] local notifications init failed: $e');
        }
      }

      /// Shows a notification on [channelId] (must be one of
      /// [PushChannels.chat]/[PushChannels.offers]/[PushChannels.jobStatus]).
      /// `id` is derived from [payload]'s hash so re-showing the same
      /// notification (e.g. a retried FCM delivery) updates it in place
      /// instead of stacking duplicates in the shade.
      Future<void> show({
        required String channelId,
        required String title,
        String? body,
        String? payload,
      }) async {
        try {
          await _plugin.show(
            payload?.hashCode ?? DateTime.now().millisecondsSinceEpoch,
            title,
            body,
            NotificationDetails(
              android: AndroidNotificationDetails(
                channelId,
                channelId,
                importance: Importance.high,
                priority: Priority.high,
              ),
              iOS: const DarwinNotificationDetails(),
            ),
            payload: payload,
          );
        } catch (e) {
          if (kDebugMode) debugPrint('[Push] local notification show failed: $e');
        }
      }
    }
    ```
  Run: `cd mobile && flutter test test/core/local_notifications_test.dart` → **expected pass**.

- [ ] **Step 8 — failing test: `_onForeground` routes kind-mapped messages to a local notification and
  kind-less messages to the existing banner, gated by the shared dedup.**
  Extend `mobile/test/core/push_test.dart` — add a way to observe the routing decision without a real
  plugin, by giving `PushService` an injectable `showLocalNotification` seam (added in Step 9) and
  testing the pure routing function it delegates to. Add to the file:
    ```dart
    group('foreground routing (Task C2)', () {
      setUp(NotificationDedup.resetForTest);

      test('kind-mapped data → local notification on the mapped channel, not a banner', () {
        String? shownChannel;
        final routed = PushService.routeForeground(
          notificationTitle: 'New offer',
          notificationBody: 'You got an offer',
          data: {'type': 'offer', 'job_id': '5', 'notification_id': '9'},
          showLocal: (channelId, title, body, payload) => shownChannel = channelId,
        );
        expect(routed, isTrue);
        expect(shownChannel, 'offers');
      });

      test('kind-less data falls back to the AppBanners banner', () {
        var localCalled = false;
        final routed = PushService.routeForeground(
          notificationTitle: 'Plain',
          notificationBody: null,
          data: <String, dynamic>{},
          showLocal: (_, __, ___, ____) => localCalled = true,
        );
        expect(routed, isTrue);
        expect(localCalled, isFalse); // caller falls back to showForegroundBanner
      });

      test('a second delivery of the same notification id is dropped entirely', () {
        final data = {'type': 'offer', 'job_id': '5', 'notification_id': '9'};
        var localCallCount = 0;
        void local(String c, String t, String? b, String? p) => localCallCount++;
        PushService.routeForeground(
            notificationTitle: 'New offer', data: data, showLocal: local);
        final routedAgain = PushService.routeForeground(
            notificationTitle: 'New offer', data: data, showLocal: local);
        expect(routedAgain, isFalse);
        expect(localCallCount, 1);
      });
    });
    ```
  Add `import 'package:terrajobs/core/notification_dedup.dart';` to the test file's imports.
  Run: `cd mobile && flutter test test/core/push_test.dart` → **expected fail** (`routeForeground` does
  not exist).

- [ ] **Step 9 — implement the routing + wire `_onForeground` and `start()`.**
  Edit `mobile/lib/core/push.dart`:
  - Add imports: `import 'local_notifications.dart';`, `import 'notification_dedup.dart';`,
    `import 'push_channels.dart';`.
  - Add a field `final LocalNotifications _local;` and thread it through the constructor for testability,
    mirroring `NotificationsProvider`'s existing `{RealtimeService? realtime, PushService? push}`
    pattern:
    ```dart
    PushService(this.api, {LocalNotifications? local})
        : _local = local ?? LocalNotifications();
    ```
  - In `start()`, after `messaging.onTokenRefresh.listen(_register);`, add:
    ```dart
    await _local.init(onTap: _onLocalNotificationTap);
    ```
    (`_onLocalNotificationTap` is added as a job-only stub in this task; Task C4 extends it to route by
    kind the same way `_onOpened` does.)
    ```dart
    void _onLocalNotificationTap(String? payload) {
      if (payload == null) return;
      try {
        final data = Map<String, dynamic>.from(jsonDecode(payload) as Map);
        _onOpened(RemoteMessage(data: data.map((k, v) => MapEntry(k, '$v'))));
      } catch (_) {}
    }
    ```
    Add `import 'dart:convert';` for `jsonDecode`.
  - Add the pure routing decision as a `@visibleForTesting` static method (kept static/pure so Step 8's
    tests need no widget pump or plugin):
    ```dart
    /// Pure routing decision for a foreground FCM message: true if this
    /// notification id has not been surfaced yet this session (and the
    /// caller should now display it, via [showLocal] when the kind maps to a
    /// channel, or the AppBanners banner otherwise); false if another surface
    /// already claimed this id (spec §6.1 single dedup point).
    @visibleForTesting
    static bool routeForeground({
      required String? notificationTitle,
      String? notificationBody,
      required Map<String, dynamic> data,
      required void Function(String channelId, String title, String? body,
              String? payload)
          showLocal,
    }) {
      final id = (data['notification_id'] ?? data['id'])?.toString();
      if (!NotificationDedup.claim(id)) return false;
      final channel = PushChannels.forKind(data['type']?.toString());
      if (channel != null) {
        showLocal(channel, notificationTitle ?? 'TerraJobs', notificationBody,
            jsonEncode(data));
      }
      return true;
    }
    ```
  - Rewrite `_onForeground`:
    ```dart
    void _onForeground(RemoteMessage m) {
      final n = m.notification;
      if (n == null) return;
      final routed = routeForeground(
        notificationTitle: n.title,
        notificationBody: n.body,
        data: m.data,
        showLocal: (channelId, title, body, payload) =>
            _local.show(channelId: channelId, title: title, body: body, payload: payload),
      );
      if (!routed) return;
      final channel = PushChannels.forKind(m.data['type']?.toString());
      if (channel == null) {
        // Unmapped kind — fall back to the pre-existing in-app banner.
        showForegroundBanner(
          title: n.title,
          body: n.body,
          id: (m.data['notification_id'] ?? m.data['id'])?.toString() ?? n.title,
          jobId: _jobIdFrom(m),
        );
      }
    }
    ```
  - Extend the C1 background handler stub to reuse the same channel map (still isolate-safe — no
    `AppBanners`/`navigatorKey` touched):
    ```dart
    @pragma('vm:entry-point')
    Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      }
      if (message.notification != null) return; // OS already displays these.
      final channel = PushChannels.forKind(message.data['type']?.toString());
      if (channel == null) return;
      final local = LocalNotifications();
      await local.init();
      await local.show(
        channelId: channel,
        title: message.data['title']?.toString() ?? 'TerraJobs',
        body: message.data['body']?.toString(),
        payload: jsonEncode(message.data),
      );
    }
    ```
  Run: `cd mobile && flutter test test/core/push_test.dart` → **expected pass** (all groups, including
  the pre-existing four).

- [ ] **Step 10 — failing test: the WS banner path claims through the same dedup registry.**
  Extend `mobile/test/providers/notifications_provider_test.dart`:
    ```dart
    test('a WS notification claims the shared dedup id before showing its banner', () async {
      NotificationDedup.resetForTest();
      final api = _ScriptedApi();
      final p = NotificationsProvider(api);
      addTearDown(p.dispose);
      // First claim of id '9' — banner may show.
      expect(NotificationDedup.claim('9'), isTrue);
      // Simulate what _onRealtimeEvent -> _showBanner does for the same id:
      // a second claim of the same id must fail — this is the exact guarantee
      // Task C2 wires into _showBanner itself.
      expect(NotificationDedup.claim('9'), isFalse);
    });
    ```
  Add `import 'package:terrajobs/core/notification_dedup.dart';` to the test file's imports.
  Run: `cd mobile && flutter test test/providers/notifications_provider_test.dart` → passes already
  (this step only pins the registry's cross-provider-reachable contract as a regression guard; no
  production code changed yet — the real wiring is Step 11).

- [ ] **Step 11 — wire `_showBanner` through the same dedup point.**
  Edit `mobile/lib/providers/notifications_provider.dart`:
  - Add `import '../core/notification_dedup.dart';`.
  - In `_showBanner`, before the `AppBanners.show(...)` call, add:
    ```dart
    final id = note is Map ? note['id']?.toString() : null;
    if (!NotificationDedup.claim(id)) return;
    ```
    and remove the now-redundant `id:` computation inside the `AppBanners.show(...)` call, passing the
    local `id` variable instead.
  Run: `cd mobile && flutter test test/providers/notifications_provider_test.dart` → **expected pass**
  (existing tests unaffected — none of them exercise `_showBanner` with a repeated id).

- [ ] **Step 12 — full regression + analyze.**
  `cd mobile && flutter analyze` clean. `cd mobile && flutter test` → full suite green (291 baseline +
  ~11 new).

- [ ] **Step 13 — commit.**
  `git add mobile/pubspec.yaml mobile/pubspec.lock mobile/lib/core/push_channels.dart mobile/lib/core/notification_dedup.dart mobile/lib/core/local_notifications.dart mobile/lib/core/push.dart mobile/lib/providers/notifications_provider.dart mobile/test/core/push_channels_test.dart mobile/test/core/notification_dedup_test.dart mobile/test/core/local_notifications_test.dart mobile/test/core/push_test.dart mobile/test/providers/notifications_provider_test.dart`
  then commit: `feat(push): local notification channels, kind routing, single dedup point`.

---

### Task C3: POST_NOTIFICATIONS runtime permission — capture the result, denied-state hint

`AndroidManifest.xml` already declares `POST_NOTIFICATIONS` (Phase A, Task 23) and
`PushService.start()` already calls `messaging.requestPermission(...)` — but only after
`NotificationsProvider.connectRealtime()` fires, which only happens once `AuthProvider.isAuthenticated`
flips true (`main.dart`'s `_syncRealtimeToAuth`), and `start()`'s own `_started` guard makes it
call exactly once per app session. So "request on first app-authenticated launch, not at cold start"
is **already true structurally** — that part needs no new wiring. What's missing: the
`NotificationSettings` result is discarded (`await messaging.requestPermission(...)` — return value
never read), so the app has no idea whether the user granted, denied, or has a provisional (iOS)
grant, and there's no UX for the denied case.

**Files:**
- `mobile/lib/core/push.dart` (modify — capture + expose `PushPermissionStatus`)
- `mobile/lib/providers/notifications_provider.dart` (modify — forward status + dismiss state)
- `mobile/lib/ui/components/permission_hint_banner.dart` (new — dismissible hint)
- `mobile/lib/screens/home_screen.dart` (modify — render the hint above the tab `IndexedStack`)
- `mobile/lib/l10n/app_en.arb`, `mobile/lib/l10n/app_uz.arb`, `mobile/lib/l10n/app_ru.arb` (modify — 3
  new keys, real uz/ru translations)
- Tests: `mobile/test/core/push_test.dart` (extend), `mobile/test/providers/notifications_provider_test.dart`
  (extend), `mobile/test/ui/components/permission_hint_banner_test.dart` (new),
  `mobile/test/screens/home_screen_test.dart` (extend)

**Interfaces:**
- Produces: `enum PushPermissionStatus { unknown, granted, denied }` in `mobile/lib/core/push.dart`;
  `ValueListenable<PushPermissionStatus> PushService.permissionStatus`. iOS `provisional` and
  `authorized` both map to `granted` (task requirement: "iOS provisional/authorized handled").
- Produces: `NotificationsProvider.pushPermissionDenied -> bool`, `NotificationsProvider.hintDismissed
  -> bool`, `NotificationsProvider.dismissPermissionHint() -> void`.
- No OS-settings deep link is wired in this task — the hint is informational-only with a dismiss
  action (spec explicitly defers the Settings-screen toggle to a later phase; wiring a real
  "open app settings" intent needs a new package — `url_launcher` (already a dependency) cannot open
  the OS notification-settings screen, only web/mail/tel URLs — so that stays out of scope here rather
  than adding an unplanned dependency).

- [ ] **Step 1 — failing test: `requestPermission`'s result is captured and exposed.**
  Extend `mobile/test/core/push_test.dart`:
    ```dart
    group('permission status (Task C3)', () {
      test('starts unknown before any request', () {
        final push = PushService(fakeApiClient());
        expect(push.permissionStatus.value, PushPermissionStatus.unknown);
      });
    });
    ```
  Add imports to the test file: `import 'package:terrajobs/core/push.dart' show PushService,
  PushPermissionStatus;` (replaces the existing bare `push.dart` import) and
  `import '../helpers/test_stubs.dart';` (for `fakeApiClient()` — add if not already imported).
  Run: `cd mobile && flutter test test/core/push_test.dart` → **expected fail** (`PushPermissionStatus`
  undefined; `PushService.permissionStatus` getter undefined).

- [ ] **Step 2 — implement the enum + `ValueNotifier` + capture in `start()`.**
  Edit `mobile/lib/core/push.dart`:
  - Add above `class PushService`:
    ```dart
    /// Coarse notification-permission state, captured from
    /// `FirebaseMessaging.requestPermission`'s result (previously discarded).
    /// iOS `provisional` (quiet, no-banner delivery until the user promotes
    /// it) counts as [granted] — the app should not nag about it.
    enum PushPermissionStatus { unknown, granted, denied }
    ```
  - Add a field + getter to `PushService`:
    ```dart
    final ValueNotifier<PushPermissionStatus> _permissionStatus =
        ValueNotifier(PushPermissionStatus.unknown);

    /// Listenable permission state — [NotificationsProvider] forwards changes
    /// as `notifyListeners()` so screens can react without touching FCM
    /// directly.
    ValueListenable<PushPermissionStatus> get permissionStatus => _permissionStatus;
    ```
    Add `import 'package:flutter/foundation.dart' show ...` already covers `ValueNotifier`/
    `ValueListenable` (both live in `flutter/foundation.dart`, already imported).
  - Replace:
    ```dart
    await messaging.requestPermission(alert: true, badge: true, sound: true);
    ```
    with:
    ```dart
    final settings =
        await messaging.requestPermission(alert: true, badge: true, sound: true);
    _permissionStatus.value = switch (settings.authorizationStatus) {
      AuthorizationStatus.authorized || AuthorizationStatus.provisional =>
        PushPermissionStatus.granted,
      AuthorizationStatus.denied => PushPermissionStatus.denied,
      AuthorizationStatus.notDetermined => PushPermissionStatus.unknown,
    };
    ```
  Run: `cd mobile && flutter test test/core/push_test.dart` → **expected pass**.

- [ ] **Step 3 — failing test: `NotificationsProvider` forwards permission status and tracks
  dismissal.**
  Extend `mobile/test/providers/notifications_provider_test.dart`:
    ```dart
    group('push permission (Task C3)', () {
      test('pushPermissionDenied mirrors the injected PushService status', () {
        final push = PushService(_ScriptedApi());
        final p = NotificationsProvider(_ScriptedApi(), push: push);
        addTearDown(p.dispose);
        expect(p.pushPermissionDenied, isFalse);

        // ignore: invalid_use_of_visible_for_testing_member
        push.debugSetPermissionStatus(PushPermissionStatus.denied);
        expect(p.pushPermissionDenied, isTrue);
      });

      test('dismissPermissionHint flips hintDismissed and notifies', () {
        final p = NotificationsProvider(_ScriptedApi());
        addTearDown(p.dispose);
        var notified = false;
        p.addListener(() => notified = true);
        expect(p.hintDismissed, isFalse);
        p.dismissPermissionHint();
        expect(p.hintDismissed, isTrue);
        expect(notified, isTrue);
      });
    });
    ```
  Add `import 'package:terrajobs/core/push.dart';` to the test file's imports.
  Run: `cd mobile && flutter test test/providers/notifications_provider_test.dart` → **expected fail**
  (`push:` param not accepted by name — it already is, per the constructor signature — actual failure:
  `pushPermissionDenied`/`hintDismissed`/`dismissPermissionHint`/`debugSetPermissionStatus` undefined).

- [ ] **Step 4 — implement the forwarding + dismiss state.**
  Edit `mobile/lib/core/push.dart` — add a test-only setter next to `permissionStatus`:
    ```dart
    @visibleForTesting
    void debugSetPermissionStatus(PushPermissionStatus status) =>
        _permissionStatus.value = status;
    ```
  Edit `mobile/lib/providers/notifications_provider.dart`:
  - In the constructor body, after the existing `_realtime.onReconnected = ...` block, add:
    ```dart
    _push.permissionStatus.addListener(_onPermissionChanged);
    ```
  - Add fields/methods:
    ```dart
    bool hintDismissed = false;

    void _onPermissionChanged() => notifyListeners();

    bool get pushPermissionDenied =>
        _push.permissionStatus.value == PushPermissionStatus.denied;

    /// User closed the denied-permission hint for this session. Not
    /// persisted — a fresh cold start re-shows it if still denied (a real
    /// per-device "don't ask again" belongs to the Phase-later Settings
    /// toggle, spec §6.1).
    void dismissPermissionHint() {
      hintDismissed = true;
      notifyListeners();
    }
    ```
  - In `dispose()`, before `_realtime.dispose();`, add:
    `_push.permissionStatus.removeListener(_onPermissionChanged);`.
  - Add `import '../core/push.dart';` (only `PushService` was imported before via a different path —
    confirm the existing `import '../core/push.dart';` line already covers `PushPermissionStatus` too,
    same file).
  Run: `cd mobile && flutter test test/providers/notifications_provider_test.dart` → **expected pass**.

- [ ] **Step 5 — failing test: `PermissionHintBanner` renders and dismisses.**
  Write `mobile/test/ui/components/permission_hint_banner_test.dart`:
    ```dart
    import 'package:flutter/material.dart';
    import 'package:flutter_test/flutter_test.dart';
    import 'package:terrajobs/ui/app_theme.dart';
    import 'package:terrajobs/ui/components/permission_hint_banner.dart';

    void main() {
      testWidgets('shows title/body and calls onDismiss on close tap',
          (tester) async {
        var dismissed = false;
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: PermissionHintBanner(
              title: 'Turn on notifications',
              body: 'You will miss offers and messages.',
              dismissLabel: 'Dismiss',
              onDismiss: () => dismissed = true,
            ),
          ),
        ));
        expect(find.text('Turn on notifications'), findsOneWidget);
        expect(find.text('You will miss offers and messages.'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close));
        await tester.pump();
        expect(dismissed, isTrue);
      });
    }
    ```
  Run: `cd mobile && flutter test test/ui/components/permission_hint_banner_test.dart` → **expected
  fail** (file not found).

- [ ] **Step 6 — implement `PermissionHintBanner`.**
  Write `mobile/lib/ui/components/permission_hint_banner.dart`:
    ```dart
    import 'package:flutter/material.dart';

    import '../tokens.dart';
    import 'glass_card.dart';

    /// Dismissible inline hint shown when notification permission was denied,
    /// so the user understands why offers/messages/status updates stop
    /// arriving. Persistent — unlike [AppBanners], it does not auto-dismiss;
    /// only the close button clears it (session-scoped, spec §6.1: a real
    /// Settings toggle is Phase-later).
    class PermissionHintBanner extends StatelessWidget {
      const PermissionHintBanner({
        super.key,
        required this.title,
        required this.body,
        required this.dismissLabel,
        required this.onDismiss,
      });

      final String title;
      final String body;
      final String dismissLabel;
      final VoidCallback onDismiss;

      @override
      Widget build(BuildContext context) {
        final t = AppTokens.of(context);
        final theme = Theme.of(context);
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: GlassCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.notifications_off_outlined, color: t.warning, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 4),
                      Text(body,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: t.textSecondary)),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: dismissLabel,
                  onPressed: onDismiss,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ),
        );
      }
    }
    ```
  Run: `cd mobile && flutter test test/ui/components/permission_hint_banner_test.dart` → **expected
  pass**.

- [ ] **Step 7 — add 3 ARB keys (real uz/ru translations) and regenerate.**
  All three files currently end with `"notificationsError": ...` as the last key (verified: line
  469-470 of `app_en.arb`, line 315 of `app_uz.arb`/`app_ru.arb`, each immediately before the closing
  `}`). Edit each file's tail:

  `mobile/lib/l10n/app_en.arb` — replace:
    ```json
      "notificationsError": "Could not update notification",
      "@notificationsError": {}
    }
    ```
    with:
    ```json
      "notificationsError": "Could not update notification",
      "@notificationsError": {},
      "notificationsPermissionDeniedTitle": "Turn on notifications",
      "@notificationsPermissionDeniedTitle": { "description": "Denied-permission hint title (Task C3)." },
      "notificationsPermissionDeniedBody": "You won't get alerts for offers, messages, or job updates until notifications are allowed.",
      "@notificationsPermissionDeniedBody": { "description": "Denied-permission hint body." },
      "notificationsPermissionDeniedDismiss": "Dismiss",
      "@notificationsPermissionDeniedDismiss": { "description": "Denied-permission hint close button." }
    }
    ```

  `mobile/lib/l10n/app_uz.arb` — replace:
    ```json
      "notificationsError": "Bildirishnomani yangilashda xato"
    }
    ```
    with:
    ```json
      "notificationsError": "Bildirishnomani yangilashda xato",
      "notificationsPermissionDeniedTitle": "Bildirishnomalarni yoqing",
      "notificationsPermissionDeniedBody": "Ruxsat berilmaguncha takliflar, xabarlar va ish yangilanishlari haqida ogohlantirilmaysiz.",
      "notificationsPermissionDeniedDismiss": "Yopish"
    }
    ```

  `mobile/lib/l10n/app_ru.arb` — replace:
    ```json
      "notificationsError": "Не удалось обновить уведомление"
    }
    ```
    with:
    ```json
      "notificationsError": "Не удалось обновить уведомление",
      "notificationsPermissionDeniedTitle": "Включите уведомления",
      "notificationsPermissionDeniedBody": "Пока уведомления не разрешены, вы не узнаете о новых предложениях, сообщениях и статусах работ.",
      "notificationsPermissionDeniedDismiss": "Закрыть"
    }
    ```

  Run: `cd mobile && flutter gen-l10n` → regenerates `lib/l10n/gen/app_localizations*.dart` with the 3
  new getters. VERIFICATION: `grep -n "notificationsPermissionDeniedTitle" mobile/lib/l10n/gen/app_localizations.dart`
  shows the generated getter. `cd mobile && flutter test test/l10n/l10n_test.dart` → **expected pass**
  (regression — confirms all 3 locales still parse).

- [ ] **Step 8 — failing test: `HomeScreen` shows the hint when denied, hides it once dismissed.**
  Extend `mobile/test/screens/home_screen_test.dart` (reuse the file's existing `_pumpHirerWithJobs`/
  `_pump` fixture pattern, but inject a `NotificationsProvider` built with a `PushService` whose status
  is forced denied):
    ```dart
    testWidgets('denied push permission shows the dismissible hint on the tab shell',
        (tester) async {
      mockSecureStorage();
      final push = PushService(fakeApiClient());
      // ignore: invalid_use_of_visible_for_testing_member
      push.debugSetPermissionStatus(PushPermissionStatus.denied);
      final notifications = NotificationsProvider(fakeApiClient(), push: push);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth(_workerUser())),
          ChangeNotifierProvider(create: (_) => JobsProvider(fakeApiClient())),
          ChangeNotifierProvider(create: (_) => WalletProvider(fakeApiClient())),
          ChangeNotifierProvider<NotificationsProvider>.value(value: notifications),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
          Provider<AppLifecycleManager>(
            create: (_) => AppLifecycleManager(onPause: () {}, onResume: () {}),
            dispose: (_, m) => m.dispose(),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: const HomeScreen(),
        ),
      ));
      await tester.pump();
      expect(find.text('Turn on notifications'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(find.text('Turn on notifications'), findsNothing);
    });
    ```
  Add imports as needed (`terrajobs/core/push.dart`, `terrajobs/providers/jobs_provider.dart`,
  `terrajobs/providers/wallet_provider.dart` if not already present in the file).
  Run: `cd mobile && flutter test test/screens/home_screen_test.dart` → **expected fail** (hint text
  never appears — `HomeScreen` doesn't render it yet).

- [ ] **Step 9 — wire the hint into `HomeScreen`.**
  Edit `mobile/lib/screens/home_screen.dart`:
  - Add imports: `import '../ui/components/permission_hint_banner.dart';`.
  - In `_HomeScreenState.build`, after `final isWorker = user.isWorker;`, add:
    `final notifications = context.watch<NotificationsProvider>();`.
  - Replace:
    ```dart
    return Scaffold(
      body: IndexedStack(index: safeIndex, children: pages),
    ```
    with:
    ```dart
    return Scaffold(
      body: Column(
        children: [
          if (notifications.pushPermissionDenied && !notifications.hintDismissed)
            PermissionHintBanner(
              title: t.notificationsPermissionDeniedTitle,
              body: t.notificationsPermissionDeniedBody,
              dismissLabel: t.notificationsPermissionDeniedDismiss,
              onDismiss: notifications.dismissPermissionHint,
            ),
          Expanded(child: IndexedStack(index: safeIndex, children: pages)),
        ],
      ),
    ```
  Run: `cd mobile && flutter test test/screens/home_screen_test.dart` → **expected pass**.

- [ ] **Step 10 — full regression + analyze.**
  `cd mobile && flutter analyze` clean. `cd mobile && flutter test` → full suite green.

- [ ] **Step 11 — commit.**
  `git add mobile/lib/core/push.dart mobile/lib/providers/notifications_provider.dart mobile/lib/ui/components/permission_hint_banner.dart mobile/lib/screens/home_screen.dart mobile/lib/l10n/app_en.arb mobile/lib/l10n/app_uz.arb mobile/lib/l10n/app_ru.arb mobile/lib/l10n/gen mobile/test/core/push_test.dart mobile/test/providers/notifications_provider_test.dart mobile/test/ui/components/permission_hint_banner_test.dart mobile/test/screens/home_screen_test.dart mobile/test/l10n/l10n_test.dart`
  then commit: `feat(push): capture permission result; denied-state dismissible hint`.

---

### Task C4: Deep-link by kind (chat → conversation, else → job)

Today both tap paths (`FirebaseMessaging.onMessageOpenedApp`/`getInitialMessage` in `push.dart`, and
the WS in-app banner's "View" action in `notifications_provider.dart`) always deep-link to `/job`,
ignoring `data['type']`. A chat push (`data={"type": "chat", "conversation_id": ..., "job_id": ...}`,
see `backend/notifications/services.py:notify_new_message`) today opens the job instead of the
conversation. This task fixes both surfaces through one shared helper, adds the missing `/chat` route,
and adds best-effort read reconciliation using the notification id.

**Files:**
- `mobile/lib/core/deep_link.dart` (new — shared kind-based navigation, used by both `push.dart` and
  `notifications_provider.dart`)
- `mobile/lib/screens/chat_screen.dart` (modify — add `ChatRouteArgs`)
- `mobile/lib/main.dart` (modify — `/chat` route)
- `mobile/lib/core/push.dart` (modify — route taps by kind via the shared helper; mark-read;
  drop the now-unused `app_keys.dart` import and the superseded `_jobIdFrom`)
- `mobile/lib/providers/notifications_provider.dart` (modify — `_showBanner`'s "View" action routes by
  kind too; drop the now-unused `app_keys.dart` import)
- Tests: `mobile/test/core/push_test.dart` (extend — `pumpHost` gains the `/chat` route; new routing
  tests)

**Interfaces:**
- Produces: `void openNotificationDeepLink({required String? kind, int? jobId, int?
  conversationId})` in `mobile/lib/core/deep_link.dart` — `kind == 'chat'` (with a non-null `jobId`)
  pushes `/chat` with `ChatRouteArgs(jobId, conversationId)`; every other non-null `jobId` pushes `/job`
  (unchanged shape: `arguments: jobId as int`, exactly like today).
- Produces: `class ChatRouteArgs { final int jobId; final int? conversationId; }`
  (`mobile/lib/screens/chat_screen.dart`) and a new `/chat` case in `main.dart`'s `onGenerateRoute`,
  mirroring the existing `/job` case's `settings.arguments as <Type>` pattern rather than a literal
  `/chat/<id>` path segment (consistent with how `/job` already works in this codebase, not a literal
  reading of spec §3.3's `/chat/<conversationId>` wording).
- Consumes (data payload shape, unchanged from what the backend already sends — verified in
  `backend/notifications/services.py`): `data.type` (kind: `chat` | `offer` | `offer_accepted` |
  `offer_declined` | `offer_rescinded` | `application` | `attached` | `day_submitted` |
  `day_confirmed`), `data.job_id`, `data.conversation_id` (chat only).
- **Gap flagged for the backend workstream** (not fixed here — client only): `data.notification_id` is
  read by this task (`push.dart` already had `m.data['notification_id'] ?? m.data['id']` since Phase A)
  but **is not currently populated** — `notifications/services.py`'s `push()` passes only the caller's
  `data` dict (e.g. `{"type": "offer", "job_id": ...}`) into `_send_fcm`, which never adds the
  `Notification.id` it just created. Until the backend workstream adds it, every `_markRead` call in
  this task's tap handler is skipped (`notificationId == null`) — a safe no-op, not a crash — and
  dedup (Task C2) falls back to its `?? n.title` sentinel for the rare case a WS and FCM delivery race
  for the exact same event. See the consolidated backend-contract list at the end of this file.

- [ ] **Step 1 — add `ChatRouteArgs` next to `ChatScreen`.**
  Edit `mobile/lib/screens/chat_screen.dart` — insert immediately above `class ChatScreen extends
  StatefulWidget {`:
    ```dart
    /// Arguments for the `/chat` named route (Task C4). `ChatScreen` needs two
    /// fields (unlike `/job`'s bare `int`), so a tiny typed args class stands
    /// in for `settings.arguments` — same `onGenerateRoute` shape as `/job`,
    /// just with a struct instead of a primitive.
    class ChatRouteArgs {
      const ChatRouteArgs({required this.jobId, this.conversationId});
      final int jobId;
      final int? conversationId;
    }

    ```
  VERIFICATION: `cd mobile && flutter analyze` clean (no unused-class warnings — it's used starting
  Step 2).

- [ ] **Step 2 — failing test: shared deep-link helper routes by kind.**
  Extend `mobile/test/core/push_test.dart`:
  - Update the existing `pumpHost` helper to also register `/chat` (matching the shape Step 4 adds to
    `main.dart`):
    ```dart
    Future<void> pumpHost(WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        navigatorKey: navigatorKey,
        theme: AppTheme.light(),
        home: const Scaffold(body: SizedBox.shrink()),
        onGenerateRoute: (settings) {
          if (settings.name == '/job' && settings.arguments is int) {
            return MaterialPageRoute(
              builder: (_) => Scaffold(body: Text('JOB ${settings.arguments}')),
            );
          }
          if (settings.name == '/chat' && settings.arguments is ChatRouteArgs) {
            final args = settings.arguments as ChatRouteArgs;
            return MaterialPageRoute(
              builder: (_) => Scaffold(
                  body: Text('CHAT job=${args.jobId} convo=${args.conversationId}')),
            );
          }
          return null;
        },
      ));
    }
    ```
  - Add imports: `import 'package:terrajobs/core/deep_link.dart';`,
    `import 'package:terrajobs/screens/chat_screen.dart' show ChatRouteArgs;`,
    `import 'package:firebase_messaging/firebase_messaging.dart';` (needed for the `RemoteMessage(data:
    {...})` fixtures used by the `routeNotificationTap` tests below — not previously imported by this
    test file since the pre-Task-C2/C4 tests only ever called `PushService.showForegroundBanner` with
    plain named arguments, never a `RemoteMessage`).
  - Add a new group:
    ```dart
    group('deep link by kind (Task C4)', () {
      testWidgets('chat kind opens /chat with jobId + conversationId', (tester) async {
        await pumpHost(tester);
        openNotificationDeepLink(kind: 'chat', jobId: 7, conversationId: 3);
        await tester.pumpAndSettle();
        expect(find.text('CHAT job=7 convo=3'), findsOneWidget);
      });

      testWidgets('non-chat kind opens /job', (tester) async {
        await pumpHost(tester);
        openNotificationDeepLink(kind: 'offer', jobId: 12);
        await tester.pumpAndSettle();
        expect(find.text('JOB 12'), findsOneWidget);
      });

      testWidgets('a null kind (kind-less banner fallback) still opens /job', (tester) async {
        await pumpHost(tester);
        openNotificationDeepLink(kind: null, jobId: 5);
        await tester.pumpAndSettle();
        expect(find.text('JOB 5'), findsOneWidget);
      });

      testWidgets('chat kind with no jobId is a no-op (cannot open ChatScreen without one)',
          (tester) async {
        await pumpHost(tester);
        openNotificationDeepLink(kind: 'chat', jobId: null, conversationId: 3);
        await tester.pumpAndSettle();
        expect(find.textContaining('CHAT'), findsNothing);
        expect(find.textContaining('JOB'), findsNothing);
      });

      testWidgets(
          'PushService.routeNotificationTap: chat-kind tap payload opens /chat with conversationId',
          (tester) async {
        await pumpHost(tester);
        PushService.routeNotificationTap(
            RemoteMessage(data: {'type': 'chat', 'job_id': '7', 'conversation_id': '3'}));
        await tester.pumpAndSettle();
        expect(find.text('CHAT job=7 convo=3'), findsOneWidget);
      });

      testWidgets('PushService.routeNotificationTap: job-kind tap payload opens /job',
          (tester) async {
        await pumpHost(tester);
        PushService.routeNotificationTap(
            RemoteMessage(data: {'type': 'offer', 'job_id': '12'}));
        await tester.pumpAndSettle();
        expect(find.text('JOB 12'), findsOneWidget);
      });
    });
    ```
  Run: `cd mobile && flutter test test/core/push_test.dart` → **expected fail**
  (`openNotificationDeepLink`/`PushService.routeNotificationTap` undefined).

- [ ] **Step 3 — implement `openNotificationDeepLink`.**
  Write `mobile/lib/core/deep_link.dart`:
    ```dart
    import 'package:flutter/material.dart';

    import '../screens/chat_screen.dart' show ChatRouteArgs;
    import 'app_keys.dart';

    /// Deep-link navigation shared by every notification-tap/action surface —
    /// FCM system-notification taps, locally-posted-notification taps (Task
    /// C2), and the in-app banner "View" action (WS and FCM alike). Kind
    /// comes from `data['type']` (spec §6.1): `chat` opens the conversation;
    /// everything else opens the job. A `chat` kind with no [jobId] is a
    /// no-op — `ChatScreen` requires one and there's nothing sane to open.
    void openNotificationDeepLink({
      required String? kind,
      int? jobId,
      int? conversationId,
    }) {
      if (kind == 'chat') {
        if (jobId == null) return;
        navigatorKey.currentState?.pushNamed('/chat',
            arguments: ChatRouteArgs(jobId: jobId, conversationId: conversationId));
        return;
      }
      if (jobId != null) {
        navigatorKey.currentState?.pushNamed('/job', arguments: jobId);
      }
    }
    ```
  Run: `cd mobile && flutter test test/core/push_test.dart` → the 4 `openNotificationDeepLink` tests
  **pass**; the 2 `routeNotificationTap` tests still **fail** (undefined) — expected at this point.

- [ ] **Step 4 — `/chat` route in `main.dart`.**
  Edit `mobile/lib/main.dart`:
  - Add `import 'screens/chat_screen.dart';`.
  - In `onGenerateRoute`, after the existing `/job` block, add:
    ```dart
    if (settings.name == '/chat' && settings.arguments is ChatRouteArgs) {
      final args = settings.arguments as ChatRouteArgs;
      return MaterialPageRoute(
        builder: (_) =>
            ChatScreen(jobId: args.jobId, conversationId: args.conversationId),
      );
    }
    ```
  VERIFICATION: `cd mobile && flutter analyze` clean.

- [ ] **Step 5 — wire `push.dart`'s tap handlers through the shared helper; add mark-read; retire
  `_jobIdFrom`.**
  Edit `mobile/lib/core/push.dart`:
  - Add `import 'deep_link.dart';`; remove `import 'app_keys.dart';` (no longer referenced directly —
    `deep_link.dart` owns the `navigatorKey` touch now).
  - Replace `_jobIdFrom` with a generic id parser reused for job/conversation/notification ids:
    ```dart
    static int? _idFrom(dynamic raw) =>
        raw is int ? raw : int.tryParse('${raw ?? ''}');
    ```
  - Update the C2-authored `_onForeground` fallback-banner branch's `jobId: _jobIdFrom(m)` to
    `jobId: _idFrom(m.data['job_id'])`.
  - Add the pure, testable routing entry point + mark-read, replacing the old `_onOpened` body:
    ```dart
    /// Deep-links from a tapped notification's payload, by kind. Pure/static
    /// (no API access) so it's directly testable without mocking Firebase or
    /// the network — shared by FCM-native taps and locally-posted-
    /// notification taps (`_onLocalNotificationTap`, Task C2).
    @visibleForTesting
    static void routeNotificationTap(RemoteMessage m) {
      openNotificationDeepLink(
        kind: m.data['type']?.toString(),
        jobId: _idFrom(m.data['job_id']),
        conversationId: _idFrom(m.data['conversation_id']),
      );
    }

    /// User tapped a system notification (background/terminated) or a
    /// locally-posted one (Task C2): deep-link in, then best-effort mark the
    /// source notification read (payload carries the id — spec §6.1 read
    /// reconciliation; currently a no-op until the backend workstream adds
    /// `notification_id` to the FCM data payload, see Task C4's Interfaces).
    void _onOpened(RemoteMessage m) {
      routeNotificationTap(m);
      final notificationId = _idFrom(m.data['notification_id'] ?? m.data['id']);
      if (notificationId != null) _markRead(notificationId);
    }

    Future<void> _markRead(int id) async {
      try {
        await api.post('/notifications/$id/read/');
      } catch (e) {
        if (kDebugMode) debugPrint('[Push] mark-read failed: $e');
      }
    }
    ```
  - Update `showForegroundBanner`'s `onAction` to go through the same helper (identical resulting
    behaviour for the kind-less messages it's still called for — Task C2 routed kind-mapped messages to
    local notifications instead):
    ```dart
    onAction: jobId != null
        ? () => openNotificationDeepLink(kind: null, jobId: jobId)
        : null,
    ```
  Run: `cd mobile && flutter test test/core/push_test.dart` → **expected pass** (all groups, including
  the two `routeNotificationTap` tests from Step 2 and the four pre-existing `showForegroundBanner`
  tests, unaffected since kind-less routing is behaviourally identical to before).

- [ ] **Step 6 — route the WS banner's "View" action by kind too.**
  Edit `mobile/lib/providers/notifications_provider.dart`:
  - Add `import '../core/deep_link.dart';`; remove `import '../core/app_keys.dart';` (no longer
    referenced directly).
  - Replace `_showBanner`'s body:
    ```dart
    void _showBanner(RealtimeEvent e) {
      final note = e.raw['notification'];
      final body = e.body;
      final jobId = e.jobId;
      final id = note is Map ? note['id']?.toString() : null;
      if (!NotificationDedup.claim(id)) return;
      // conversation_id isn't hoisted to the WS frame's top level the way
      // job_id is (see backend/notifications/services.py:_broadcast_ws) —
      // it's nested inside notification.data, same shape the REST
      // /notifications/ list endpoint already returns.
      final data = note is Map ? note['data'] : null;
      final conversationId = data is Map
          ? (data['conversation_id'] is int
              ? data['conversation_id'] as int
              : int.tryParse('${data['conversation_id']}'))
          : null;
      AppBanners.show(
        id: id,
        title: e.title ?? 'Notification',
        body: (body == null || body.isEmpty) ? null : body,
        actionLabel: jobId != null ? 'View' : null,
        onAction: jobId != null
            ? () => openNotificationDeepLink(
                kind: e.event, jobId: jobId, conversationId: conversationId)
            : null,
      );
    }
    ```
  Run: `cd mobile && flutter test test/providers/notifications_provider_test.dart` → **expected pass**
  (no existing test exercises a chat-kind WS event's onAction, so this is additive; regression-only run
  here — a dedicated chat-routing test for this path is deferred to Chat v2 / Phase D's inbox work,
  where `RealtimeEvent` fixtures with a populated `notification.data.conversation_id` already exist for
  chat features).

- [ ] **Step 7 — full regression + analyze.**
  `cd mobile && flutter analyze` clean (confirms both removed `app_keys.dart` imports are truly unused
  and nothing else broke). `cd mobile && flutter test` → full suite green.

- [ ] **Step 8 — commit.**
  `git add mobile/lib/core/deep_link.dart mobile/lib/screens/chat_screen.dart mobile/lib/main.dart mobile/lib/core/push.dart mobile/lib/providers/notifications_provider.dart mobile/test/core/push_test.dart`
  then commit: `feat(push): deep-link by notification kind (chat -> conversation, else -> job)`.

---

### Task C5: iOS APNs readiness

Firebase's iOS SDK cannot hand out an FCM token until APNs has handed the app its own device token —
on a free-signed build (today's only option per spec §12/§15 until a paid Apple Developer account
exists) that never happens, so `messaging.getToken()` can hang or throw. This task gates the token
round-trip behind `getAPNSToken()`, keeps everything else (permission request, foreground/opened
listeners, local notifications) wired regardless, and prepares — without enabling — the iOS
push-capability plist/entitlement pieces so the day a paid account exists, only a signing-side change
is needed, not a code change.

**Files:**
- `mobile/lib/core/push.dart` (modify — APNs gate in `start()`)
- `mobile/ios/Runner/Info.plist` (modify — `UIBackgroundModes` + a documented, deliberately-NOT-wired
  entitlement note)

**Interfaces:** none new (internal to `start()`'s control flow). No test seam exists for
`FirebaseMessaging.instance` itself (unlike `ApiClient`/`RealtimeService`, it's not constructor-injected
anywhere in this codebase) and `defaultTargetPlatform`-gated platform-channel calls aren't exercisable
in `flutter test` — this task is VERIFICATION-only, per the phase brief's own framing for this task.

- [ ] **Step 1 — gate the FCM token round-trip behind a real APNs token on iOS.**
  Edit `mobile/lib/core/push.dart` — replace the full body of `start()` (as left by Tasks C1–C4) with:
    ```dart
    Future<void> start() async {
      if (_started || kIsWeb) return;
      try {
        if (Firebase.apps.isEmpty) {
          await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
        }
        final messaging = FirebaseMessaging.instance;

        final settings =
            await messaging.requestPermission(alert: true, badge: true, sound: true);
        _permissionStatus.value = switch (settings.authorizationStatus) {
          AuthorizationStatus.authorized || AuthorizationStatus.provisional =>
            PushPermissionStatus.granted,
          AuthorizationStatus.denied => PushPermissionStatus.denied,
          AuthorizationStatus.notDetermined => PushPermissionStatus.unknown,
        };
        // Let iOS surface notifications while the app is foregrounded too.
        await messaging.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );

        // iOS needs a real APNs token before FCM will hand out a device
        // token — that requires the Push Notifications entitlement from a
        // PAID Apple Developer account (spec §12/§15). On today's
        // free-signed build (or the simulator) this stays null forever:
        // skip the token round-trip instead of letting getToken() hang or
        // throw, but keep every other listener wired so this starts
        // working the day the entitlement exists — no code change needed
        // then, only the paid-account signing step (see Step 2).
        var apnsReady = true;
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
          final apnsToken = await messaging.getAPNSToken();
          apnsReady = apnsToken != null;
          if (!apnsReady && kDebugMode) {
            debugPrint('[Push] no APNs token yet (free-signed build or '
                'simulator) — skipping FCM token registration on iOS.');
          }
        }

        if (apnsReady) {
          final token = await messaging.getToken();
          if (token != null) await _register(token);
          messaging.onTokenRefresh.listen(_register);
        }
        await _local.init(onTap: _onLocalNotificationTap);

        FirebaseMessaging.onMessage.listen(_onForeground);
        FirebaseMessaging.onMessageOpenedApp.listen(_onOpened);
        final initial = await messaging.getInitialMessage();
        if (initial != null) _onOpened(initial);

        _started = true;
      } catch (e) {
        if (kDebugMode) debugPrint('[Push] FCM disabled: $e');
      }
    }
    ```
  VERIFICATION: `cd mobile && flutter analyze` clean. `cd mobile && flutter test test/core/push_test.dart`
  → still passes (Android-only test host; `defaultTargetPlatform` defaults to Android in `flutter test`,
  so the new iOS branch is never entered here — that's expected and fine, it's covered by the iOS build
  check in Step 3, not by this suite).

- [ ] **Step 2 — document the deferred entitlement; add the safe, signing-independent plist piece.**
  Edit `mobile/ios/Runner/Info.plist` — insert between the existing `NSAppTransportSecurity` dev-only
  block's closing `</dict>` and `<key>NSCameraUsageDescription</key>`:
    ```xml
    		<!-- ============================================================== -->
    		<!-- PUSH READINESS (Task C5, Phase C).                             -->
    		<!-- UIBackgroundModes/remote-notification is safe to declare now — -->
    		<!-- it needs no code-signing entitlement and has no effect until   -->
    		<!-- APNs is actually configured. It lets a backgrounded app wake   -->
    		<!-- briefly to handle a silent push once push goes live.           -->
    		<!--                                                                -->
    		<!-- aps-environment (Runner.entitlements) is NOT added yet: a free -->
    		<!-- personal-team signing profile (spec §12 — how this app is      -->
    		<!-- installed on the owner's iPhone today) cannot carry the Push   -->
    		<!-- Notifications capability, and hand-editing                     -->
    		<!-- Runner.xcodeproj/project.pbxproj's CODE_SIGN_ENTITLEMENTS       -->
    		<!-- outside Xcode risks corrupting the project file. When the      -->
    		<!-- paid Apple Developer account exists: open Xcode -> Runner      -->
    		<!-- target -> Signing & Capabilities -> "+ Capability" -> Push     -->
    		<!-- Notifications. Xcode generates Runner.entitlements with        -->
    		<!-- aps-environment=development itself and wires the build         -->
    		<!-- setting — no manual entitlements file needed.                  -->
    		<!-- ============================================================== -->
    		<key>UIBackgroundModes</key>
    		<array>
    			<string>remote-notification</string>
    		</array>
    ```
  VERIFICATION:
  - `grep -n "UIBackgroundModes" mobile/ios/Runner/Info.plist` → present.
  - `grep -n "aps-environment" mobile/ios/Runner/Info.plist` → the documentation comment is present
    (confirms the note isn't lost to a future Xcode plist rewrite going unnoticed — same rationale as
    the existing ATS comment's own note about Xcode stripping XML comments).
  - `plutil -lint mobile/ios/Runner/Info.plist` → `OK` (valid plist XML after the manual edit).

- [ ] **Step 3 — iOS build verification.**
  `cd mobile && flutter build ios --no-codesign` → succeeds (proves the plist change is well-formed and
  the new `start()` control flow compiles for the iOS target; `--no-codesign` sidesteps the free-ID
  signing walkthrough entirely, so this runs unattended). `cd mobile && flutter test` → full suite
  green (no client tests are iOS-specific; regression only).

- [ ] **Step 4 — commit.**
  `git add mobile/lib/core/push.dart mobile/ios/Runner/Info.plist` then commit:
  `feat(push): gate iOS FCM token registration behind a real APNs token`.

---

### Task C6: Device token lifecycle on logout — backend unregister before local token clear

**Finding, stated up front:** the task brief assumes `main.dart`'s `beforeLogout` closure needs new
wiring to call push unregister "before token clear." Reading the actual code shows this ordering
**already exists structurally** and needs no `main.dart` change:
`AuthProvider.logout()` → `_teardown()` → `beforeLogout()` (set in `main.dart` to
`notifications.stopPolling(); notifications.disconnectRealtime();`) → *then* `tokens.clear()` (see
`mobile/lib/providers/auth_provider.dart:91-96`), and `NotificationsProvider.disconnectRealtime()`
**already** calls `_realtime.disconnect(); _push.stop();`. So `PushService.stop()` already runs before
`tokens.clear()` today. What's actually missing is entirely inside `PushService.stop()` itself: it only
ever calls `FirebaseMessaging.instance.deleteToken()` — there is no backend call to drop the
`DeviceToken` row, so a stale token silently keeps receiving pushes for the next user who logs into the
same device until the backend's periodic dead-token prune (spec §11) happens to catch it via an FCM
`UnregisteredError`, which can take days. This task closes that gap inside `stop()`.

**Files:**
- `mobile/lib/core/push.dart` (modify — track the last successfully-registered token; `stop()` calls
  backend unregister before `deleteToken()`; `deleteToken` becomes an injectable seam for testability)
- Tests: `mobile/test/core/push_test.dart` (extend), `mobile/test/providers/notifications_provider_test.dart`
  (extend — confirms `disconnectRealtime()` still reaches `push.stop()`, closing the loop with the
  already-passing `auth_provider_test.dart` "logout runs teardown BEFORE clearing tokens" test)

**Interfaces:**
- Produces (client → backend, **assumed — the backend workstream must implement this exact
  contract**): `POST /devices/unregister/` with JSON body `{"token": "<fcm-token>"}`, called with the
  same auth header as every other authenticated request. Mirrors the existing
  `POST /devices/register/` (`backend/notifications/urls.py`, `name="device-register"`) convention —
  `DeviceToken.token` is already `unique=True` (`backend/notifications/models.py:16`), so the token
  alone is sufficient to look up and delete/deactivate the row; no `platform` field is needed on
  unregister. **Not built by this client-only workstream** — flagged here and in the consolidated
  contract list at the end of this file for the backend workstream to match.
- Produces: `PushService(this.api, {LocalNotifications? local, Future<void> Function()? deleteToken})`
  — `deleteToken` defaults to `() => FirebaseMessaging.instance.deleteToken()`; injectable so tests can
  observe call order without a platform channel.
- Produces (test-only): `@visibleForTesting void debugSetLastToken(String token)`.

- [ ] **Step 1 — failing test: `stop()` unregisters before deleting the local token, using the last
  successfully-registered token.**
  Extend `mobile/test/core/push_test.dart`:
    ```dart
    class _RecordingUnregisterApi extends ApiClient {
      _RecordingUnregisterApi(this.order) : super(FakeTokenStore());
      final List<String> order;
      String? lastUnregisterToken;

      @override
      Future<dynamic> post(String path, {Object? body}) async {
        if (path == '/devices/unregister/') {
          order.add('unregister');
          lastUnregisterToken = (body as Map)['token'] as String?;
        }
        return {};
      }
    }

    class _ThrowingUnregisterApi extends ApiClient {
      _ThrowingUnregisterApi() : super(FakeTokenStore());
      @override
      Future<dynamic> post(String path, {Object? body}) async {
        if (path == '/devices/unregister/') {
          throw const ServerException('boom', statusCode: 500);
        }
        return {};
      }
    }

    group('device token lifecycle on logout (Task C6)', () {
      test('stop() unregisters with the last registered token, then deletes it', () async {
        final order = <String>[];
        final api = _RecordingUnregisterApi(order);
        final push = PushService(api, deleteToken: () async {
          order.add('deleteToken');
        })
          // ignore: invalid_use_of_visible_for_testing_member
          ..debugSetLastToken('tok-abc');

        await push.stop();

        expect(order, ['unregister', 'deleteToken']);
        expect(api.lastUnregisterToken, 'tok-abc');
      });

      test('stop() with no prior successful registration skips unregister '
          'but still deletes the local token', () async {
        final order = <String>[];
        final api = _RecordingUnregisterApi(order);
        final push = PushService(api, deleteToken: () async {
          order.add('deleteToken');
        });

        await push.stop();

        expect(order, ['deleteToken']);
      });

      test('an unregister failure still lets deleteToken run (best-effort, '
          'matches _register\'s error handling)', () async {
        final order = <String>[];
        final push = PushService(_ThrowingUnregisterApi(), deleteToken: () async {
          order.add('deleteToken');
        })
          // ignore: invalid_use_of_visible_for_testing_member
          ..debugSetLastToken('tok-1');

        await push.stop();

        expect(order, ['deleteToken']);
      });
    });
    ```
  Add `import 'package:terrajobs/core/api_client.dart';` and `import '../helpers/test_stubs.dart';` to
  the test file's imports if not already present (`FakeTokenStore` lives there).
  Run: `cd mobile && flutter test test/core/push_test.dart` → **expected fail** (`deleteToken` named
  param and `debugSetLastToken` undefined; `stop()` never calls `/devices/unregister/`).

- [ ] **Step 2 — implement: track the last registered token; `stop()` unregisters before deleting.**
  Edit `mobile/lib/core/push.dart`:
  - Update the constructor and fields:
    ```dart
    PushService(
      this.api, {
      LocalNotifications? local,
      Future<void> Function()? deleteToken,
    })  : _local = local ?? LocalNotifications(),
          _deleteToken =
              deleteToken ?? (() => FirebaseMessaging.instance.deleteToken());

    final ApiClient api;
    final LocalNotifications _local;
    final Future<void> Function() _deleteToken;

    bool _started = false;

    /// The token the backend currently has on file for this device — null
    /// until [_register] succeeds. [stop] uses this to know what to
    /// unregister; a token that only ever failed to register server-side has
    /// nothing to unregister.
    String? _lastToken;
    ```
  - Update `_register` to record success:
    ```dart
    Future<void> _register(String token) async {
      try {
        final platform =
            defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
        await api.post(
          '/devices/register/',
          body: {'token': token, 'platform': platform},
        );
        _lastToken = token;
      } catch (e) {
        if (kDebugMode) debugPrint('[Push] token register failed: $e');
      }
    }
    ```
  - Replace `stop()`:
    ```dart
    /// Drop this device's token on logout so the next user doesn't inherit
    /// pushes. Unregisters server-side FIRST (so the backend stops targeting
    /// this token even if the local deleteToken call below fails for any
    /// reason), then deletes the local FCM token. Both steps are
    /// best-effort — a network hiccup during logout must never block the
    /// logout itself (mirrors [AuthProvider]'s teardown contract).
    Future<void> stop() async {
      if (kIsWeb) return;
      if (_lastToken != null) {
        await _unregister(_lastToken!);
        _lastToken = null;
      }
      try {
        await _deleteToken();
      } catch (_) {}
      _started = false;
    }

    Future<void> _unregister(String token) async {
      try {
        await api.post('/devices/unregister/', body: {'token': token});
      } catch (e) {
        if (kDebugMode) debugPrint('[Push] token unregister failed: $e');
      }
    }
    ```
  - Add the test seam next to `debugSetPermissionStatus`:
    ```dart
    @visibleForTesting
    void debugSetLastToken(String token) => _lastToken = token;
    ```
  Run: `cd mobile && flutter test test/core/push_test.dart` → **expected pass**.

- [ ] **Step 3 — failing test: `disconnectRealtime()` still reaches `push.stop()` (closes the loop with
  the already-passing `auth_provider_test.dart` ordering test).**
  Extend `mobile/test/providers/notifications_provider_test.dart`:
    ```dart
    class _RecordingPush extends PushService {
      _RecordingPush(super.api, this.order);
      final List<String> order;

      @override
      Future<void> start() async => order.add('push.start');

      @override
      Future<void> stop() async => order.add('push.stop');
    }

    group('push lifecycle (Task C6)', () {
      test('disconnectRealtime stops the push service — the device-token '
          'teardown AuthProvider.logout relies on via beforeLogout', () {
        final order = <String>[];
        final push = _RecordingPush(_ScriptedApi(), order);
        final p = NotificationsProvider(_ScriptedApi(), push: push);
        addTearDown(p.dispose);

        p.disconnectRealtime();

        expect(order, ['push.stop']);
      });
    });
    ```
  Add `import 'package:terrajobs/core/push.dart';` to the test file's imports.
  Run: `cd mobile && flutter test test/providers/notifications_provider_test.dart` → passes immediately
  (no production code change needed — `disconnectRealtime()` already calls `_push.stop()`; this step
  exists purely to pin the contract as a regression guard now that `stop()`'s behaviour actually
  matters for correctness, per the Finding above).

- [ ] **Step 4 — full regression + analyze.**
  `cd mobile && flutter analyze` clean. `cd mobile && flutter test` → full suite green (291 baseline +
  all tests added across C1–C6).

- [ ] **Step 5 — commit.**
  `git add mobile/lib/core/push.dart mobile/test/core/push_test.dart mobile/test/providers/notifications_provider_test.dart`
  then commit: `feat(push): unregister device token server-side before clearing it on logout`.

---

## Cross-workstream contract (backend workstream must match)

These are consumed or produced by this client workstream but implemented server-side by a different
workstream. Listed once here as the single source of truth for this file; also called out inline at
the task that depends on them.

1. **`POST /devices/unregister/`** (Task C6) — body `{"token": "<fcm-token>"}`, same auth as
   `POST /devices/register/`. Should delete or deactivate the matching `DeviceToken` row
   (`backend/notifications/models.py`) looked up by its unique `token` field. Client sends this from
   `PushService.stop()` before deleting the local FCM token; failure is non-fatal client-side (logout
   always completes) but a missing/broken endpoint means stale tokens never get cleaned up promptly.

2. **FCM `data` payload must include `notification_id`** (Tasks C2, C4) — `backend/notifications/services.py`'s
   `push()` currently passes only the caller-supplied `data` dict (e.g. `{"type": "offer", "job_id":
   5}`) into `_send_fcm`, which never adds the `Notification.id` it just created. The client has
   expected `data['notification_id']` since Phase A (`mobile/lib/core/push.dart`'s original dedup
   fallback) and this workstream's Task C4 uses it for best-effort read reconciliation
   (`POST /notifications/<id>/read/` on tap) and Task C2's session dedup. Until added, both degrade
   safely (no crash) but read-state never reconciles from a push tap and dedup falls back to a weaker
   title-based sentinel for near-simultaneous WS+FCM deliveries of the same event.

3. **Existing payload shape this client relies on (already correct, no backend change needed)** —
   confirmed by reading `backend/notifications/services.py`'s `notify_*` helpers: `data.type` (kind:
   `chat` | `offer` | `offer_accepted` | `offer_declined` | `offer_rescinded` | `application` |
   `attached` | `day_submitted` | `day_confirmed`), `data.job_id`, `data.conversation_id` (chat only).
   The client derives its deep-link route and local-notification channel from `type` alone — no
   separate `route` field is required from the backend.

4. **Nice-to-have, non-blocking:** `backend/notifications/services.py:_broadcast_ws` hoists `job_id`
   to the WS frame's top level but not `conversation_id` — Task C4's `_showBanner` works around this by
   reading `notification.data.conversation_id` from the nested payload instead. Hoisting it alongside
   `job_id` would simplify that client code but is not required for correctness.
# Phase C — Backend FCM Send + Token Lifecycle (Tasks C7–C11)

**Workstream:** Backend push delivery mechanics — everything from "a `Notification`/event exists and needs
to reach a device" onward. Does **not** own: the `Notification` list/unread-count read model, the
`/ws/user/` snapshot-on-connect protocol, or the chat conversation-level socket (`/ws/chat/<id>/`) — those
belong to the read-model and chat-v2 workstreams referenced inline where this workstream's output feeds
them.

**Repo:** `backend/` (Django). Run tests from `backend/`:
`.venv/bin/python manage.py test <app> -v 2`

**Baseline files this workstream touches:**
- `backend/notifications/services.py` — `push()`, `_send_fcm()`, `_get_firebase_app()`, `_broadcast_ws()`,
  named helpers (`notify_offer_received`, `notify_day_submitted`, `notify_new_message`, ...).
- `backend/notifications/models.py` — `Notification`, `DeviceToken`.
- `backend/notifications/views.py`, `backend/notifications/urls.py` — device registration, unread-count,
  mark-read endpoints. No unregister endpoint exists yet (added in C10).
- `backend/notifications/serializers.py` — `DeviceTokenSerializer`, `NotificationSerializer`.
- `backend/notifications/tests.py` — **does not exist yet**; created fresh in C7 (no notifications test
  module currently in the repo — `ls backend/notifications/` has no `tests.py`).
- `backend/config/settings.py` — `FIREBASE_CREDENTIALS` (~line 202, gates real Firebase init),
  `REST_FRAMEWORK["PAGE_SIZE"] = 20` (~line 177).

**Callers outside this app (read-only context, not modified except where C11 says so):**
- `backend/chat/consumers.py:82` and `backend/chat/views.py:84` both call
  `notifications.services.notify_new_message(message)` after `chat.services.post_message(...)`.
- `backend/jobs/services.py` calls `notify_application_received`, `notify_offer_received`,
  `notify_offer_accepted`, `notify_offer_declined`, `notify_offer_rescinded`, `notify_worker_attached`,
  `notify_day_submitted`, `notify_day_confirmed` — all via `push()`. Their call signatures are untouched
  by this workstream; only what happens *inside* `push()` after they call it changes.

**Firebase test safety invariant (must hold before and after every task):** `FIREBASE_CREDENTIALS` is
unset in the test environment, so `_get_firebase_app()` already returns `None` and real `firebase_admin`
network calls never fire in CI today. C7 additionally installs a monkeypatchable module-level send hook so
tests can exercise the retry/chunking/payload logic *without* relying on that gate (i.e. tests simulate
`app is not None` by injecting a fake) — both safety nets stay in place simultaneously.

**Environment prerequisite (verify before starting C7):** `firebase-admin>=6.4` is declared in
`backend/requirements.txt:10` but is **not currently installed** in this checkout's `.venv`
(`ls backend/.venv/lib/python3.14/site-packages/ | grep -i firebase` returns nothing at plan-drafting
time). Every task from C7 onward imports real `firebase_admin.messaging` classes (`AndroidConfig`,
`APNSConfig`, `UnregisteredError`, ...) for message construction and for constructing test doubles/asserting
`isinstance` checks — none of that requires network access or `FIREBASE_CREDENTIALS` (the SDK's message-
building classes are plain Python objects), but the package must be importable. Run
`.venv/bin/python -m pip install -r requirements.txt` (or `.venv/bin/python -m pip install firebase-admin`)
first; this is an environment setup step, not a code change, so it is not part of any task's commit.

---

## Shared design established across these tasks

`notifications/services.py` gains three new module-level pieces, introduced in C7 and built on by C8–C11:

- `_FCM_EXECUTOR = ThreadPoolExecutor(max_workers=4, thread_name_prefix="fcm-send")` — module-level,
  process-lifetime, bounded. Not per-request.
- `_fcm_sendable(message, app)` — a **module-level function reference** (default
  `_default_fcm_sendable`, calling real `messaging.send_each_for_multicast`). Tests monkeypatch
  `notifications.services._fcm_sendable` directly (`services._fcm_sendable = fake`) to intercept sends
  without touching `firebase_admin` or `_get_firebase_app()`. This is the "injectable sendable" required
  by the brief.
- `_dispatch_fcm(tokens, title, body, data)`, later extended in C8 to
  `_dispatch_fcm(tokens, title, body, data, *, collapse_key=None, channel_id=None, badge=None)` — the
  single low-level entry point every push path (helpers via `push()`, and chat via C11) funnels through.
  Handles chunking (C7), retry/backoff (C7), payload shape incl. Android/APNS config (C8), and dead-token
  pruning (C9). `tag` is not a separate parameter — C8 derives the Android notification tag from
  `collapse_key` internally (same value, so a repeat push replaces the same tray entry).

This shared surface is documented once here; each task below states only its delta.

---

### Task C7: FCM send off the request path — on_commit + bounded ThreadPoolExecutor + retry/chunking

**Files:**
- `backend/notifications/services.py` (edit)
- `backend/notifications/tests.py` (new)

**Interfaces:**

Consumes:
- `django.db.transaction.on_commit` (existing pattern already used by `_broadcast_ws`, `services.py:179`).
- `concurrent.futures.ThreadPoolExecutor` (stdlib).
- Existing `push(user, title, body, data=None)` call sites (all `notify_*` helpers) — signature unchanged.

Produces (new/changed symbols in `notifications/services.py`):
```python
_FCM_EXECUTOR = ThreadPoolExecutor(max_workers=4, thread_name_prefix="fcm-send")
_FCM_CHUNK_SIZE = 500          # FCM MulticastMessage hard limit
_FCM_MAX_ATTEMPTS = 3          # 1 initial + 2 retries
_FCM_BACKOFF_BASE = 0.5        # seconds; exponential: 0.5, 1.0

def _default_fcm_sendable(message, app):
    """Real send. Tests monkeypatch module-level `_fcm_sendable`, not this."""
    from firebase_admin import messaging
    return messaging.send_each_for_multicast(message, app=app)

_fcm_sendable = _default_fcm_sendable  # tests: services._fcm_sendable = fake_fn

def _dispatch_fcm(tokens, title, body, data):
    """Chunk tokens into <=500-token groups and submit each chunk to the
    module-level executor. Returns immediately (never blocks the caller).
    No-ops synchronously (no executor submission) if `tokens` is empty —
    matches current `_send_fcm` early-return behaviour so tests asserting
    "no push for a user with zero devices" need no executor/on_commit
    machinery. (C8 extends this signature with collapse_key/tag/channel_id/
    badge kwargs — omitted here so C7 stays scoped to dispatch mechanics,
    not payload shape.)"""

def _send_fcm_chunk(tokens, title, body, data):
    """Runs on the executor thread. Resolves `_get_firebase_app()`; no-ops
    (log only) if None — same dev-mode fallback as today. Builds the same
    `messaging.MulticastMessage(tokens=..., notification=Notification(title,
    body), data=str_data, android=AndroidConfig(priority="high"))` the
    current code builds (C8 replaces this construction with the full
    channel/collapse/APNS-aware message). Retries up to _FCM_MAX_ATTEMPTS
    times on a transient send exception, sleeping
    _FCM_BACKOFF_BASE * 2**attempt between attempts. On final failure, logs
    and gives up (no exception propagates — this runs off-thread with
    nothing to catch it). On success, hands the response to the dead-token
    pruning step (C9)."""
```

`push()` changes from calling `_send_fcm(tokens, ...)` synchronously to scheduling it:
```python
def push(user, title, body, data=None):
    data = data or {}
    notification = Notification.objects.create(user=user, title=title, body=body, data=data)
    tokens = list(DeviceToken.objects.filter(user=user, is_active=True).values_list("token", flat=True))
    transaction.on_commit(lambda: _broadcast_ws(notification))
    transaction.on_commit(lambda: _dispatch_fcm(tokens, title, body, data))
    return notification
```
(`push()` gains a `return notification` — it previously returned `None`; no existing caller inspects the
return value, verified via `grep -rn "= push(\|=push("  backend/` returning no hits, so this is additive.)

**Note on payload shape:** C7 intentionally passes the *raw* `data` dict through unchanged (still keyed by
`"type"`, no `route`/`notification_id`). C8 is the task that reshapes what `_dispatch_fcm` sends on the
wire. Keeping that split means C7's tests can assert chunking/retry/dispatch-timing in isolation without
also asserting payload shape (which would make failures ambiguous about which concern broke).

**TDD steps:**

1. Create `backend/notifications/tests.py` with a `PushDispatchTests(TestCase)` fixture: a hirer user, a
   worker user with one active `DeviceToken`. Write a failing test first:

```python
from django.test import TestCase
from django.contrib.auth import get_user_model
from accounts.models import Role
from notifications import services
from notifications.models import DeviceToken, Notification

User = get_user_model()

class PushDispatchTests(TestCase):
    def setUp(self):
        self.user = User.objects.create_user(
            username="pushee", phone="+998900000090", role=Role.WORKER, password="x",
        )
        self.token = DeviceToken.objects.create(
            user=self.user, token="tok-1", platform=DeviceToken.Platform.ANDROID,
        )
        self.calls = []
        self._orig_sendable = services._fcm_sendable
        services._fcm_sendable = self._fake_sendable
        self._orig_app = services._get_firebase_app
        services._get_firebase_app = lambda: object()  # truthy "configured" app
        self.addCleanup(self._restore)

    def _restore(self):
        services._fcm_sendable = self._orig_sendable
        services._get_firebase_app = self._orig_app

    def _fake_sendable(self, message, app):
        self.calls.append(message)
        return _FakeBatchResponse([_FakeSendResponse(success=True)] * len(message.tokens))

    def test_push_returns_before_fcm_send_happens(self):
        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            services.push(self.user, "Title", "Body", {"type": "test"})
        # push() returned already; the fake sendable must NOT have been
        # invoked yet — it only fires once on_commit callbacks run AND the
        # executor's submitted work completes.
        self.assertEqual(self.calls, [])
        for cb in callbacks:
            cb()
        services._FCM_EXECUTOR.shutdown(wait=True, cancel_futures=False)
        # re-open the executor for subsequent tests (module-level singleton)
        services._FCM_EXECUTOR = ThreadPoolExecutor(max_workers=4)
        self.assertEqual(len(self.calls), 1)
        self.assertEqual(self.calls[0].tokens, ["tok-1"])
```
   Run: `.venv/bin/python manage.py test notifications -v 2`
   Expected fail: `AttributeError: module 'notifications.services' has no attribute '_fcm_sendable'`
   (module doesn't define it yet).

2. Implement `_FCM_EXECUTOR`, `_fcm_sendable`/`_default_fcm_sendable`, `_dispatch_fcm`, `_send_fcm_chunk`
   in `services.py`; wire `push()` to call `_dispatch_fcm` via `on_commit` as shown above. Keep the
   existing dead-token pruning logic (moved into `_send_fcm_chunk`, unchanged in this task — C9 tightens
   it). Delete the now-unused synchronous `_send_fcm` (its body is absorbed into `_dispatch_fcm` +
   `_send_fcm_chunk`); update the module docstring's "three delivery channels" description accordingly.
   Run the same test. Expected pass.

3. Add `test_push_no_devices_is_a_noop`: user with zero `DeviceToken` rows → `push()` still creates the
   `Notification` row and runs the WS on_commit callback, but schedules no executor work (assert
   `self.calls == []` even after draining on_commit callbacks — no chunk was ever submitted because
   `_dispatch_fcm` short-circuits on empty tokens). Run, confirm it already passes (guards the early-return
   behaviour carried over from the old `_send_fcm`).

4. Add `test_retry_on_transient_failure`: `_fake_sendable` raises `ConnectionError` on the first call for a
   given chunk and returns a success `_FakeBatchResponse` on the second; assert `_fcm_sendable` was called
   twice for one chunk and no exception escaped `_dispatch_fcm`/the executor. Use
   `unittest.mock.patch.object(services, "_FCM_BACKOFF_BASE", 0)` (or equivalent) so the test doesn't
   sleep for real. Run: expected fail (`_send_fcm_chunk` doesn't retry yet, only 1 call recorded).
   Implement the retry loop with `time.sleep(_FCM_BACKOFF_BASE * 2 ** attempt)`. Run: expected pass.

5. Add `test_chunking_over_500_tokens`: create 501 active `DeviceToken` rows for one user (bulk_create with
   distinct `token` values), call `push()`, drain on_commit + executor, assert `_fcm_sendable` was called
   twice with `len(message.tokens) == 500` then `== 1` (in either order — assert as a sorted-length set
   `{500, 1}`, not order, since chunk submission order across threads isn't guaranteed to be preserved in
   assertion timing though `_dispatch_fcm` iterates chunks in a stable order when submitting). Run:
   expected fail (`_dispatch_fcm` sends all 501 in one `MulticastMessage`). Implement chunking via
   `[tokens[i:i + _FCM_CHUNK_SIZE] for i in range(0, len(tokens), _FCM_CHUNK_SIZE)]`, one `_send_fcm_chunk`
   submission per chunk. Run: expected pass.

6. Run the full existing suite to confirm no regressions from the `push()` signature/behaviour change:
   `.venv/bin/python manage.py test jobs chat notifications wallet -v 2` — expected all pass (jobs/chat
   tests call the `notify_*` helpers transitively through job/chat actions; none assert on FCM internals
   today, verified via `grep -n "_send_fcm\|_fcm" backend/jobs/tests.py backend/chat/*.py` returning no
   hits, so none of them can be sensitive to the internal rename).

7. Commit (scoped):
   `git add backend/notifications/services.py backend/notifications/tests.py`
   `git commit -m "feat(notifications): dispatch FCM send off-request via on_commit + threadpool with retry/chunking"`

---

### Task C8: FCM payload correctness — data payload, Android channel/collapse, APNSConfig

**Files:**
- `backend/notifications/services.py` (edit)
- `backend/notifications/tests.py` (edit)

**Interfaces:**

Consumes:
- `firebase_admin.messaging.{AndroidConfig, AndroidNotification, APNSConfig, APNSPayload, Aps, ApsAlert}`
  (all already available — `firebase-admin>=6.4` is in `backend/requirements.txt`).
- `_dispatch_fcm`/`_send_fcm_chunk` from C7 (signature extended, see below).
- `data.get("type")` on the internal `Notification.data` dict passed into `push()` by every `notify_*`
  helper (unchanged by this task) — used as the FCM `kind` source. **Not renamed**: `Notification.data`
  keeps `"type"` as its key (consumed by `_broadcast_ws`'s `event` field and the notifications list API,
  both out of this workstream's scope) — C8 only changes what goes out over the wire to FCM, mapping
  `type -> kind` at the boundary.

Produces — **this is the contract the CLIENT workstream (Phase C client tasks) consumes.** The FCM message
`data` payload (all values sent as strings per FCM's data-payload requirement, existing
`{k: str(v) for k, v in data.items() if v is not None}` stringification kept) has exactly these keys:

| key               | always present? | example                          |
|-------------------|------------------|-----------------------------------|
| `kind`            | yes              | `"offer"`, `"chat"`, `"day_confirmed"` |
| `route`           | yes              | `"/job/42"`, `"/chat/7"`          |
| `notification_id` | no — omitted when there is no backing `Notification` row (chat pushes, see C11) | `"318"` |
| `job_id`          | no — present for job-scoped kinds | `"42"`                    |
| `conversation_id` | no — present for chat kind        | `"7"`                     |

Route derivation (`kind` -> `route`):
```python
def _route_for(kind, *, job_id=None, conversation_id=None):
    if kind == "chat" and conversation_id is not None:
        return f"/chat/{conversation_id}"
    if job_id is not None:
        return f"/job/{job_id}"
    return None
```

Android channel derivation (`kind` -> one of the client's three channels: `chat` / `offers` / `job_status`,
per spec §6.1):
```python
_CHANNEL_BY_KIND = {
    "chat": "chat",
    "application": "offers", "attached": "offers", "offer": "offers",
    "offer_accepted": "offers", "offer_declined": "offers", "offer_rescinded": "offers",
    "day_submitted": "job_status", "day_confirmed": "job_status",
}

def _channel_for_kind(kind):
    return _CHANNEL_BY_KIND.get(kind, "job_status")
```

Collapse/tag derivation — **only chat collapses** (per brief: "chat: one collapsing push per conversation,
not per message"; offer/job-status pushes are individually meaningful and must NOT collapse into each
other):
```python
def _collapse_key_for(kind, conversation_id):
    if kind == "chat" and conversation_id is not None:
        return f"chat_{conversation_id}"
    return None
```

`_dispatch_fcm` / `_send_fcm_chunk` signatures extended (additive kwargs, C7 callers updated):
```python
def _dispatch_fcm(tokens, title, body, data, *, collapse_key=None, channel_id=None, badge=None): ...
def _send_fcm_chunk(tokens, title, body, data, *, collapse_key, channel_id, badge): ...
```

Message construction inside `_send_fcm_chunk` (replaces the C7/current bare `AndroidConfig(priority="high")`):
```python
android_notification = messaging.AndroidNotification(
    channel_id=channel_id, tag=collapse_key,  # tag == collapse_key: same value re-collapses the tray entry
)
android = messaging.AndroidConfig(
    priority="high", collapse_key=collapse_key, notification=android_notification,
)
apns = messaging.APNSConfig(
    headers={"apns-collapse-id": collapse_key} if collapse_key else None,
    payload=messaging.APNSPayload(
        aps=messaging.Aps(
            alert=messaging.ApsAlert(title=title, body=body),
            badge=badge, sound="default", content_available=True,
        ),
    ),
)
message = messaging.MulticastMessage(
    tokens=tokens,
    notification=messaging.Notification(title=title, body=body),
    data=str_data, android=android, apns=apns,
)
```
(`apns` is built and attached unconditionally — inert without a paid Apple developer account per spec
§6.1/§15, but structurally correct and unit-testable via the fake sendable.)

`push()` wires `kind`/`route`/badge computation in and passes the new kwargs to `_dispatch_fcm`:
```python
def push(user, title, body, data=None):
    data = data or {}
    notification = Notification.objects.create(user=user, title=title, body=body, data=data)
    tokens = list(DeviceToken.objects.filter(user=user, is_active=True).values_list("token", flat=True))
    kind = data.get("type")
    conversation_id = data.get("conversation_id")
    fcm_data = {"kind": kind, "route": _route_for(kind, job_id=data.get("job_id"), conversation_id=conversation_id),
                "notification_id": notification.id, "job_id": data.get("job_id"),
                "conversation_id": conversation_id}
    badge = Notification.objects.filter(user=user, read_at__isnull=True).count()
    transaction.on_commit(lambda: _broadcast_ws(notification))
    transaction.on_commit(lambda: _dispatch_fcm(
        tokens, title, body, fcm_data,
        collapse_key=_collapse_key_for(kind, conversation_id),
        channel_id=_channel_for_kind(kind), badge=badge,
    ))
    return notification
```
(`fcm_data`'s `None`-valued keys — e.g. `job_id` on a chat notification — are dropped by the existing
`{k: str(v) for k, v in data.items() if v is not None}` filter in `_send_fcm_chunk`, so the table above
holds exactly: no `null`/`"None"` strings leak into the wire payload.)

**TDD steps:**

1. Add failing test `test_offer_payload_shape` to `PushDispatchTests`: call
   `services.notify_offer_received(job, worker_profile)` (build minimal `Job`/`HirerProfile`/
   `WorkerProfile`/`Category` fixtures — mirror the setup pattern in `backend/jobs/tests.py`'s
   `JobFlowTests.setUp` for hirer/worker/job creation), drain on_commit + executor, and assert on the
   captured `MulticastMessage`:
   ```python
   msg = self.calls[0]
   self.assertEqual(msg.data["kind"], "offer")
   self.assertEqual(msg.data["route"], f"/job/{job.id}")
   self.assertEqual(msg.data["job_id"], str(job.id))
   self.assertNotIn("conversation_id", msg.data)
   self.assertEqual(msg.android.notification.channel_id, "offers")
   self.assertIsNone(msg.android.collapse_key)
   ```
   Run: `.venv/bin/python manage.py test notifications -v 2`. Expected fail: `KeyError: 'kind'` (payload
   still uses the C7 raw-`data` passthrough keyed by `"type"`).

2. Implement `_route_for`, `_channel_for_kind`, `_collapse_key_for`, extend `_dispatch_fcm`/
   `_send_fcm_chunk` kwargs, rewire `push()` as above, replace the `AndroidConfig(priority="high")`-only
   message with the full `android`+`apns` construction. Run: expected pass.

3. Add `test_chat_payload_shape_and_collapse_key`: call `services.notify_new_message(message)` (a `Message`
   in a `Conversation` with two participants, sent by one), drain, assert:
   ```python
   msg = self.calls[0]
   self.assertEqual(msg.data["kind"], "chat")
   self.assertEqual(msg.data["route"], f"/chat/{convo.id}")
   self.assertEqual(msg.data["conversation_id"], str(convo.id))
   self.assertEqual(msg.android.notification.channel_id, "chat")
   self.assertEqual(msg.android.collapse_key, f"chat_{convo.id}")
   self.assertEqual(msg.android.notification.tag, f"chat_{convo.id}")
   ```
   Run: passes immediately since `notify_new_message` still goes through `push()` at this point in the
   plan (C11 is what removes the `Notification` row and changes `notification_id` presence — this test's
   assertions here only cover kind/route/channel/collapse, all already correct via `push()`'s generic
   path). If it fails on `notification_id` being absent — it won't, because this test doesn't assert on
   `notification_id` yet (deferred to C11's test, which explicitly asserts its *absence* for chat).

4. Add `test_apns_config_shape`: on any captured message (reuse the offer test's `msg`), assert
   `msg.apns.payload.aps.alert.title == "Job offer"`, `msg.apns.payload.aps.sound == "default"`,
   `msg.apns.payload.aps.content_available is True`, `msg.apns.payload.aps.badge == <expected int>`. Run:
   should already pass after step 2's implementation (folded into the same message-construction change) —
   if written as a separate failing-first test, confirm it fails before step 2's code lands and passes
   after; sequence steps 1 and 4 together before the single implementation pass if preferred, to keep one
   failing-test-then-implement cycle instead of two.

5. Add `test_route_and_channel_per_kind` parametrized over the non-chat kinds already emitted by existing
   helpers (`application` -> `offers`, `attached` -> `offers`, `offer_accepted` -> `offers`,
   `offer_declined` -> `offers`, `offer_rescinded` -> `offers`, `day_submitted` -> `job_status`,
   `day_confirmed` -> `job_status`), calling each `notify_*` helper directly with minimal fixtures and
   asserting `msg.android.notification.channel_id` and `msg.data["kind"]`. Run and confirm all pass (no
   new implementation expected here — this locks the mapping table against regressions before C9/C11
   touch the same file).

6. Run `.venv/bin/python manage.py test notifications jobs chat wallet -v 2` — expected all pass.

7. Commit (scoped):
   `git add backend/notifications/services.py backend/notifications/tests.py`
   `git commit -m "feat(notifications): FCM payload correctness — kind/route/channel/collapse + APNSConfig"`

---

### Task C9: Dead-token pruning tightened to real invalid-token errors only

**Files:**
- `backend/notifications/services.py` (edit)
- `backend/notifications/tests.py` (edit)

**Interfaces:**

Consumes:
- `firebase_admin.messaging.UnregisteredError` (the specific exception subclass FCM's per-token response
  wraps when a token is permanently gone — this is the real class from `firebase_admin.messaging`,
  importable without an initialised Firebase app).
- The `response.responses[i].exception` per-token result already produced by
  `messaging.send_each_for_multicast` and consumed in the current `_send_fcm` (services.py:106-117) — same
  shape reused by the fake `_FakeBatchResponse`/`_FakeSendResponse` test doubles from C7/C8.

Produces (replaces the current string-matching check at services.py:110-114):
```python
def _prune_dead_tokens(tokens, response):
    """Deactivate only tokens FCM reports as durably unregistered. A per-token
    exception that is NOT UnregisteredError (e.g. a transient send failure
    surfaced per-token, or any other FCM error class) leaves the token active
    — only a chunk-level exception triggers the C7 retry path; this function
    only ever runs after a *successful* chunk send, so "retried" and "pruned"
    are mutually exclusive code paths by construction."""
    from firebase_admin import messaging
    dead = [
        token for token, resp in zip(tokens, response.responses)
        if not resp.success and isinstance(
            getattr(resp, "exception", None), messaging.UnregisteredError
        )
    ]
    if dead:
        DeviceToken.objects.filter(token__in=dead).update(is_active=False)
        logger.info("Deactivated %s stale FCM tokens", len(dead))
```
Called from `_send_fcm_chunk` immediately after a successful `_fcm_sendable(...)` call (i.e. inside the
retry loop's success branch, not in the `except` branch — an exception from the send call itself never
reaches `_prune_dead_tokens` at all, so a transient *chunk-level* failure can never deactivate anything;
this is a stronger guarantee than the old code's string-matching, which only avoided pruning by not
matching a string, not by construction).

The old `"registration-token-not-registered" in str(code)` / `"invalid-argument" in str(code)` check is
deleted outright — `invalid-argument` is no longer treated as a deactivation trigger. A malformed/rejected
token that FCM reports as `invalid-argument` (as opposed to `UnregisteredError`) now stays active; this is
a deliberate narrowing per the brief ("only... actual invalid-token responses, NOT any error") — treating
`invalid-argument` (which can also fire for payload-shape bugs, e.g. a bad token-fixture in a test, not
just a bad token) as equivalent to permanent unregistration was the over-eager behaviour being fixed.

**TDD steps:**

1. Add failing test `test_unregistered_token_deactivated`: fake sendable returns a `_FakeBatchResponse`
   where token `"tok-1"`'s response has `success=False` and
   `exception=messaging.UnregisteredError("gone")` (real class, real construction — confirm its
   `__init__` signature via `python -c "from firebase_admin.messaging import UnregisteredError; help(UnregisteredError.__init__)"`
   in `.venv` before writing the fixture, since `FirebaseError` subclasses generally require a `code`
   positional arg — adjust the fake construction to match, e.g.
   `UnregisteredError(message="gone")` or whatever the real signature demands). Call `services.push(...)`,
   drain, then assert `DeviceToken.objects.get(token="tok-1").is_active is False`. Run:
   `.venv/bin/python manage.py test notifications -v 2`. Expected fail: token still active (current code's
   string-matching doesn't fire against a real exception instance's `.code` the same way, or — if C7/C8
   left the old string-based check in place verbatim — it may coincidentally pass; if so, skip straight to
   asserting the *new* isinstance-based implementation via test 2 below and treat this as a
   characterization test rather than a red/green step, noting that explicitly in the commit).

2. Implement `_prune_dead_tokens` as above; call it from `_send_fcm_chunk`'s success branch. Run: expected
   pass.

3. Add failing test `test_transient_error_does_not_deactivate`: fake sendable's chunk-level call raises
   `ConnectionError` on every attempt (exhausts C7's `_FCM_MAX_ATTEMPTS` retries), token `"tok-1"` stays
   untouched throughout (no response object is ever produced, since the send itself never succeeded).
   Assert `DeviceToken.objects.get(token="tok-1").is_active is True` after draining, AND assert the fake
   sendable was called exactly `_FCM_MAX_ATTEMPTS` times (proves the retry path from C7 ran, not that
   pruning was merely skipped by accident). Run: should already pass given step 2's construction (pruning
   is only ever reached from the success branch) — if it fails, the bug is that `_send_fcm_chunk`'s retry
   loop is somehow reaching `_prune_dead_tokens` on a failure path; fix the control flow so pruning is
   strictly inside the `try` block's success return, not in a `finally`.

4. Add `test_invalid_argument_no_longer_deactivates`: fake per-token response has
   `success=False, exception=messaging.SenderIdMismatchError("bad")` (or any non-`UnregisteredError`
   `FirebaseError` subclass available in `firebase_admin.messaging`/`firebase_admin.exceptions` —
   confirm an appropriate real class exists via
   `.venv/bin/python -c "import firebase_admin.messaging as m; print([n for n in dir(m) if n.endswith('Error')])"`
   and pick one that is clearly not `UnregisteredError`). Assert the token stays active. Run: expected
   pass (this is the regression guard for the "NOT any error" requirement — write it even though step 2's
   implementation should already satisfy it, since this is the exact case the brief calls out).

5. Run `.venv/bin/python manage.py test notifications -v 2` — expected all pass, including all C7/C8
   tests (pruning logic sits inside `_send_fcm_chunk`, which those tests exercise indirectly but don't
   assert token state on).

6. Commit (scoped):
   `git add backend/notifications/services.py backend/notifications/tests.py`
   `git commit -m "fix(notifications): narrow dead-token pruning to UnregisteredError only"`

---

### Task C10: Device unregister endpoint (LOCKED contract for client workstream C6)

**Files:**
- `backend/notifications/serializers.py` (edit)
- `backend/notifications/views.py` (edit)
- `backend/notifications/urls.py` (edit)
- `backend/notifications/tests.py` (edit)

**Interfaces — LOCKED, this is what client workstream task C6 (logout flow) calls:**

```
Method:  POST
Path:    /api/notifications/devices/unregister/
Auth:    required (Authorization: Bearer <access token>) — 401 if missing/invalid
Body:    {"token": "<fcm-or-apns-device-token>"}   (application/json)
Success: 204 No Content (empty body) — both when the token belonged to the
         caller and was deactivated, AND when the token was already
         inactive/unknown/absent (idempotent no-op) — the client cannot
         distinguish these cases and must not need to.
Errors:  400 {"token": ["This field is required."]} if body omits `token`.
         401 if unauthenticated.
Effect:  Sets is_active=False on the DeviceToken row (does NOT delete the
         row — consistent with how C9's dead-token pruning also deactivates
         rather than deletes, preserving last_seen_at/created_at history).
         Only ever touches a DeviceToken owned by request.user — a token
         string belonging to a *different* user's device is treated as
         "unknown" (silent 204, no-op) rather than deactivating someone
         else's device. This is a deliberate scoping decision, not an
         oversight: without it, any authenticated user who obtained another
         user's token string (e.g. a leaked/shared value) could silently
         kill that other user's push notifications — an availability attack
         with no auth check protecting it. `token` is unique across the
         whole DeviceToken table (services.py model has `unique=True` on
         `token`), so `filter(token=token, user=request.user)` is exactly
         "this token, if it's mine."
```

**Deviation note from the task brief's illustrative example:** the brief's example path was
`/api/notifications/devices/unregister/`. The sibling `register` endpoint actually lives at
`/api/devices/register/` (confirmed in `backend/notifications/urls.py:12` — the `notifications.urls`
module has no `notifications/` prefix on its `devices/...` routes, only on the `notifications/...` ones).
**Locking `/api/notifications/devices/unregister/` here anyway** — the brief's example is more explicit
than the existing sibling's path and is namespaced under the app, avoiding a bare top-level `/api/devices/`
segment for a second endpoint; the existing `/api/devices/register/` path is left untouched (no route
renames in this task — that would be a breaking change to a path the client's C1-era registration flow
already depends on, out of scope here). Client workstream: use the path above, not the register path's
sibling shape.

Produces (new symbols):
```python
# serializers.py
class DeviceUnregisterSerializer(serializers.Serializer):
    token = serializers.CharField()

# views.py
class UnregisterDeviceView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        serializer = DeviceUnregisterSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        DeviceToken.objects.filter(
            token=serializer.validated_data["token"], user=request.user,
        ).update(is_active=False)
        return Response(status=status.HTTP_204_NO_CONTENT)

# urls.py — new path, added to urlpatterns:
path("notifications/devices/unregister/", UnregisterDeviceView.as_view(),
     name="device-unregister"),
```

**TDD steps:**

1. Add failing test `DeviceUnregisterTests(APITestCase)` to `backend/notifications/tests.py`:
   ```python
   class DeviceUnregisterTests(APITestCase):
       def setUp(self):
           self.user = User.objects.create_user(
               username="unreguser", phone="+998900000091", role=Role.WORKER, password="x",
           )
           self.other = User.objects.create_user(
               username="otheruser", phone="+998900000092", role=Role.WORKER, password="x",
           )
           self.token = DeviceToken.objects.create(
               user=self.user, token="tok-unreg", platform=DeviceToken.Platform.ANDROID,
           )
           self.url = reverse("device-unregister")

       def test_unregister_deactivates_own_token(self):
           self.client.force_authenticate(self.user)
           resp = self.client.post(self.url, {"token": "tok-unreg"}, format="json")
           self.assertEqual(resp.status_code, 204)
           self.token.refresh_from_db()
           self.assertFalse(self.token.is_active)

       def test_unregister_unknown_token_is_idempotent(self):
           self.client.force_authenticate(self.user)
           resp = self.client.post(self.url, {"token": "no-such-token"}, format="json")
           self.assertEqual(resp.status_code, 204)

       def test_unregister_requires_auth(self):
           resp = self.client.post(self.url, {"token": "tok-unreg"}, format="json")
           self.assertEqual(resp.status_code, 401)

       def test_unregister_does_not_affect_other_users_token(self):
           self.client.force_authenticate(self.other)
           resp = self.client.post(self.url, {"token": "tok-unreg"}, format="json")
           self.assertEqual(resp.status_code, 204)  # still idempotent-looking
           self.token.refresh_from_db()
           self.assertTrue(self.token.is_active)  # but NOT actually deactivated
   ```
   Run: `.venv/bin/python manage.py test notifications -v 2`. Expected fail:
   `NoReverseMatch: Reverse for 'device-unregister' not found.`

2. Add `DeviceUnregisterSerializer` to `serializers.py`, `UnregisterDeviceView` to `views.py`, wire the URL
   in `urls.py` (import `UnregisterDeviceView`, add the `path(...)` entry). Run: expected pass on all four
   tests.

3. Run `.venv/bin/python manage.py test notifications jobs chat wallet -v 2` — expected all pass (new
   route, no existing route/view touched).

4. Commit (scoped):
   `git add backend/notifications/serializers.py backend/notifications/views.py backend/notifications/urls.py backend/notifications/tests.py`
   `git commit -m "feat(notifications): add device unregister endpoint for logout flow"`

---

### Task C11: Chat notification volume — collapsing push per message, no Notification row per message

**Files:**
- `backend/notifications/services.py` (edit)
- `backend/notifications/tests.py` (edit)

**Scope boundary (read carefully — this task touches only the push-send half of chat notifications):**
`notify_new_message` currently does three things per participant via `push()`: (1) create a `Notification`
row, (2) broadcast over `/ws/user/` (`_broadcast_ws`, group `user_<id>`), (3) send an FCM push. This task
removes (1) and (2) for chat specifically, keeping (3). The chat message *itself* is still delivered live
to an open chat screen by `ChatConsumer`'s per-conversation group (`chat_<conversation_id>`,
`backend/chat/consumers.py`) — untouched, unaffected, still works exactly as before. What this task
deliberately does **not** build: a replacement inbox-level `/ws/user/` event for "you have a new message in
a conversation you don't have open" (so the inbox list updates live without a poll), and the per-conversation
unread-count read model the client's badge will read instead of `Notification` rows. Both are explicitly
named in the design doc (§6.2, §7.2) as belonging to the read-model / chat-v2 workstreams — flagged here as
a **follow-on dependency**, not deferred silently: after this task lands, a backgrounded chat conversation's
unread state has no realtime signal on `/ws/user/` and no source of truth until that other workstream ships
its per-conversation unread-count annotation on the conversation list endpoint. The OS-level push
notification (this task's output) is the only realtime signal for a new chat message to a user who doesn't
have the app's chat screen open, until that lands.

**Files/Interfaces:**

Consumes:
- `chat.models.Message` (unchanged) — `message.conversation`, `message.sender_id`, `message.text`.
- `_dispatch_fcm`, `_route_for`, `_collapse_key_for`, `_channel_for_kind` from C7/C8 (unchanged
  signatures).
- `transaction.on_commit` (unchanged import already present in `services.py` from C7).

Produces (replaces the current body of `notify_new_message`, `services.py:188-197`):
```python
def _push_chat_message(participant, conversation, text):
    """One participant's push for one chat message. Split out from
    notify_new_message's loop so `tokens`/`fcm_data` are fresh locals per
    call — avoids the classic late-binding closure-over-loop-variable bug
    that would arise from building the on_commit lambda directly inside a
    `for participant in ...` loop."""
    tokens = list(
        DeviceToken.objects.filter(user=participant, is_active=True)
        .values_list("token", flat=True)
    )
    kind = "chat"
    fcm_data = {
        "kind": kind,
        "route": _route_for(kind, conversation_id=conversation.id),
        "conversation_id": conversation.id,
        "job_id": conversation.job_id,
        # deliberately no "notification_id" — no Notification row backs a
        # chat push (see scope-boundary note above); the client's chat read
        # state reconciles via the conversation's own message read-receipts
        # (chat-v2 workstream), not via Notification.id.
    }
    transaction.on_commit(lambda: _dispatch_fcm(
        tokens, "New message", text, fcm_data,
        collapse_key=_collapse_key_for(kind, conversation.id),
        channel_id=_channel_for_kind(kind),
        badge=None,  # no accurate cross-conversation unread count available
                     # from this workstream post-row-removal; left unset
                     # rather than wrong. Follow-on: read-model workstream's
                     # per-conversation unread counts are the intended badge
                     # source (spec §6.2) and should feed this parameter in a
                     # later change, not invented here.
    ))


def notify_new_message(message):
    """Push-only: no Notification row, no /ws/user/ broadcast (see the
    scope-boundary note above this function in the source — read before
    changing)."""
    convo = message.conversation
    for participant in convo.participants.exclude(id=message.sender_id):
        _push_chat_message(participant, convo, message.text[:120])
```
`push()` itself (used by every non-chat helper) is **unchanged** by this task — this is chat-only.

**TDD steps:**

1. Add failing test `test_chat_messages_do_not_create_notification_rows` to `PushDispatchTests` (or a new
   `ChatPushVolumeTests(TestCase)` fixture with a `Conversation` + two participants, mirroring the
   `test_chat_payload_shape_and_collapse_key` fixture from C8):
   ```python
   def test_chat_messages_do_not_create_notification_rows(self):
       before = Notification.objects.count()
       for i in range(5):
           msg = chat_services.post_message(
               conversation=self.convo, sender=self.sender, text=f"msg {i}",
           )
           services.notify_new_message(msg)
       self.assertEqual(Notification.objects.count(), before)
   ```
   Run: `.venv/bin/python manage.py test notifications -v 2`. Expected fail: `Notification.objects.count()`
   grew by 5 (current `notify_new_message` → `push()` still creates a row per message).

2. Add failing test `test_chat_messages_still_push_with_shared_collapse_key`:
   ```python
   def test_chat_messages_still_push_with_shared_collapse_key(self):
       with self.captureOnCommitCallbacks(execute=True):
           for i in range(3):
               msg = chat_services.post_message(
                   conversation=self.convo, sender=self.sender, text=f"msg {i}",
               )
               services.notify_new_message(msg)
       self.assertEqual(len(self.calls), 3)
       collapse_keys = {m.android.collapse_key for m in self.calls}
       self.assertEqual(collapse_keys, {f"chat_{self.convo.id}"})
   ```
   Run: passes already if written after step 1's characterization, since collapse_key correctness was
   already locked by C8 — confirm it stays true through the refactor rather than expecting a red state
   here; if it fails, the regression is in the C11 implementation changing `_collapse_key_for`'s inputs
   incorrectly (e.g. passing `message.id` instead of `conversation.id`).

3. Implement `_push_chat_message` and the new `notify_new_message` as above. Run both new tests: expected
   pass.

4. Re-run the C8 chat test `test_chat_payload_shape_and_collapse_key` — its `notification_id` assertion (if
   step 3 of C8's plan added one) must now assert **absence**, not a value. Update that assertion in place:
   `self.assertNotIn("notification_id", msg.data)`. This is the one intentional edit to a prior task's test
   — flagged explicitly because the C8 task text said "deferred to C11's test, which explicitly asserts its
   absence," so this update was anticipated, not a surprise regression.

5. Run `.venv/bin/python manage.py test notifications chat -v 2` — expected all pass, including
   `chat`'s existing tests (`notify_new_message`'s call signature is unchanged, so `chat/consumers.py:82`
   and `chat/views.py:84` need no edits).

6. Run the full backend suite once for this workstream's final task:
   `.venv/bin/python manage.py test -v 2` — expected all pass across every app.

7. Commit (scoped):
   `git add backend/notifications/services.py backend/notifications/tests.py`
   `git commit -m "fix(notifications): chat pushes stop writing a Notification row per message"`

---

## Summary table

| Task | Delivers | New/changed public surface |
|------|----------|------------------------------|
| C7   | Off-request FCM dispatch (on_commit + threadpool + retry + chunking) | `_dispatch_fcm`, `_fcm_sendable` (test seam), `push()` returns the `Notification` |
| C8   | Correct wire payload | FCM `data` = `{kind, route, notification_id?, job_id?, conversation_id?}`; `AndroidConfig`/`APNSConfig` per kind |
| C9   | Safer pruning | `_prune_dead_tokens` — `UnregisteredError` only, chunk-level exceptions never prune |
| C10  | Logout cleanup | `POST /api/notifications/devices/unregister/` `{"token"}` → 204, idempotent, owner-scoped |
| C11  | Chat volume fix | `notify_new_message` — push per message (collapsing), zero `Notification` rows |

# Phase C — Notifications: Workstream 3 (Redis channel layer + reconnect resync + read model)

Tasks C12–C16. Covers: production-grade Channels layer (Redis, env-gated),
the connect-time snapshot frame, missed-event delta recovery, cursor
pagination + server-authoritative unread, and the chat-tab unread badge that
replaces the per-message `Notification` row (coordinates with workstream
C11 "backend-send", which stops writing a `Notification` row per chat
message).

**Conventions used throughout this section:**
- Backend commands run from `backend/` using `.venv/bin/python manage.py test <target> -v 2`.
- Client commands run from `mobile/` using `flutter test <target>`.
- Every task ends with the FULL backend suite (`.venv/bin/python manage.py test -v 2`) and, where client files changed, the FULL client suite (`flutter test`) both green, then exactly one commit with a scoped `git add`.
- Redis is confirmed running locally (`redis-cli ping` → `PONG`) at `localhost:6379`; the `redis` Python package is not yet installed (it ships transitively with `channels-redis`).
- No app currently has a `tests.py`/`test_*.py` for `notifications` or `chat` beyond `wallet/tests.py` and `jobs/test_api.py` conventions — this workstream introduces `notifications/test_channel_layer.py`, `notifications/test_consumers.py`, `notifications/test_views.py`, and `chat/test_views.py`, following the `test_api.py`-style naming already used in `jobs/`.

---

### Task C12: Production channel layer via env (Redis, CHANNEL_BACKEND)

**Files:**
- `backend/requirements.txt`
- `backend/config/settings.py`
- `backend/.env.example`
- `backend/README.md`
- `backend/notifications/test_channel_layer.py` (new)

**Interfaces:**

*Consumes* (env, read via the existing `env()` helper in `settings.py`):
- `CHANNEL_BACKEND` — `memory` | `redis`, default `memory`.
- `REDIS_URL` — default `redis://localhost:6379/0`, only read when `CHANNEL_BACKEND=redis`.

*Produces* — `settings.CHANNEL_LAYERS`:
```python
CHANNEL_BACKEND = env("CHANNEL_BACKEND", "memory")
REDIS_URL = env("REDIS_URL", "redis://localhost:6379/0")

if CHANNEL_BACKEND == "redis":
    CHANNEL_LAYERS = {
        "default": {
            "BACKEND": "channels_redis.core.RedisChannelLayer",
            "CONFIG": {"hosts": [REDIS_URL]},
        },
    }
else:
    CHANNEL_LAYERS = {
        "default": {"BACKEND": "channels.layers.InMemoryChannelLayer"},
    }
```
Default (`CHANNEL_BACKEND` unset) is byte-for-byte the current in-memory config, so every existing test and dev workflow is unaffected.

**TDD steps:**

1. **Failing test first** — create `backend/notifications/test_channel_layer.py`:
   ```python
   from channels.db import database_sync_to_async
   from channels.layers import get_channel_layer
   from channels.testing import WebsocketCommunicator
   from django.contrib.auth import get_user_model
   from django.test import TestCase
   from rest_framework_simplejwt.tokens import AccessToken

   from config.asgi import application

   User = get_user_model()


   class ChannelLayerBroadcastTests(TestCase):
       async def test_group_send_reaches_two_open_connections_for_same_user(self):
           user = await database_sync_to_async(User.objects.create_user)(
               username="channeltest", phone="+998900000090",
               role="worker", password="x")
           token = await database_sync_to_async(
               lambda: str(AccessToken.for_user(user)))()

           comm_a = WebsocketCommunicator(application, f"/ws/user/?token={token}")
           comm_b = WebsocketCommunicator(application, f"/ws/user/?token={token}")
           connected_a, _ = await comm_a.connect()
           connected_b, _ = await comm_b.connect()
           self.assertTrue(connected_a and connected_b)
           # Discard whatever the consumer sends on connect (today: the
           # `{"type":"connected"}` greeting; Task C13 changes its *contents*
           # to a snapshot frame but not its count, so this discard-without-
           # asserting-shape line stays valid unmodified after C13 lands).
           await comm_a.receive_json_from()
           await comm_b.receive_json_from()

           channel_layer = get_channel_layer()
           await channel_layer.group_send(
               f"user_{user.id}",
               {"type": "notify.event", "payload": {"type": "ping-test"}},
           )

           frame_a = await comm_a.receive_json_from(timeout=2)
           frame_b = await comm_b.receive_json_from(timeout=2)
           self.assertEqual(frame_a, {"type": "ping-test"})
           self.assertEqual(frame_b, {"type": "ping-test"})

           await comm_a.disconnect()
           await comm_b.disconnect()
   ```
   Run: `.venv/bin/python manage.py test notifications.test_channel_layer -v 2`
   Expected fail: passes trivially today under `InMemoryChannelLayer` (nothing is broken yet) — this step is really validating the harness. The REAL red step is running it against Redis before `channels-redis` is installed / wired:
   `CHANNEL_BACKEND=redis .venv/bin/python manage.py test notifications.test_channel_layer -v 2`
   Expected fail: `ModuleNotFoundError: No module named 'channels_redis'` (requirements not yet uncommented) or, after installing, `ImproperlyConfigured` / import error because `settings.CHANNEL_LAYERS` is still the hardcoded in-memory dict (env branch doesn't exist yet).

2. **Implement:**
   - In `backend/requirements.txt`, uncomment and pin:
     ```
     channels-redis>=4.2,<5.0    # Redis channel layer for production websockets
     ```
     (pulls in the `redis` Python client + `msgpack` transitively; compatible with the installed `channels==4.3.2` / `Django==5.1.15`).
   - Run `.venv/bin/pip install -r requirements.txt`.
   - Edit `backend/config/settings.py`: replace the hardcoded `CHANNEL_LAYERS` block (~line 189–196) with the env-driven version shown in **Interfaces** above. Keep the existing comment explaining the in-memory-for-dev tradeoff, updated to say it's now env-driven.
   - Add to `backend/.env.example` (after the `DATABASE_URL` comment block):
     ```
     # Channel layer (websockets). "memory" is fine for a single dev process;
     # "redis" is required once you run more than one ASGI worker/process.
     # CHANNEL_BACKEND=redis
     # REDIS_URL=redis://localhost:6379/0
     ```
   - Add a new `## Production websockets (Redis)` section to `backend/README.md` (after `## Run it locally`), documenting: (a) `InMemoryChannelLayer` only fans messages out *within a single process* — a multi-worker `daphne`/gunicorn+uvicorn deployment MUST set `CHANNEL_BACKEND=redis` with all workers pointed at the same `REDIS_URL`, otherwise a `group_send` from worker A never reaches a socket held open by worker B (silently dropped notifications); (b) local verification steps: `redis-cli ping` → `PONG`, then `CHANNEL_BACKEND=redis .venv/bin/python manage.py test notifications.test_channel_layer -v 2`.

3. Run: `.venv/bin/python manage.py test notifications.test_channel_layer -v 2` (default settings, memory layer) → expect `OK`.
4. Run: `CHANNEL_BACKEND=redis .venv/bin/python manage.py test notifications.test_channel_layer -v 2` → expect `OK` (proves the Redis wiring — connection, pub/sub, group_send fan-out — actually works against the local Redis).
5. Run full backend suite (default settings): `.venv/bin/python manage.py test -v 2` → expect all existing tests still pass (in-memory default unchanged).
6. `git add backend/requirements.txt backend/config/settings.py backend/.env.example backend/README.md backend/notifications/test_channel_layer.py`
   Commit: `feat(notifications): env-driven Redis channel layer (CHANNEL_BACKEND)`

---

### Task C13: Connect-time snapshot frame

**Files:**
- `backend/notifications/consumers.py`
- `backend/notifications/test_consumers.py` (new)

**Interfaces:**

*Consumes:* nothing new over the wire — same `ws/user/?token=<JWT>` handshake. Internally reads `Notification.objects.filter(user=self.user)` (count of unread + newest id).

*Produces* — the **first** frame `UserConsumer` sends after `accept()`, replacing today's bare `{"type": "connected"}` greeting (confirmed unused by the client — `mobile/lib/core/realtime.dart`'s `RealtimeEvent` has no consumer that branches on `type == 'connected'`, so this is a safe, non-breaking replacement):
```json
{"type": "snapshot", "unread": 2, "latest_id": 417}
```
`latest_id` is `null` when the user has zero notifications ever. Shape:
```python
{"type": "snapshot", "unread": <int>, "latest_id": <int | null>}
```
This is exactly the frame a reconnecting client needs to decide, without any REST round-trip, whether it's already caught up (`latest_id == local latest`) or has a gap to fill (Task C14's `since_id` endpoint).

**TDD steps:**

1. **Failing test first** — create `backend/notifications/test_consumers.py`:
   ```python
   from channels.db import database_sync_to_async
   from channels.testing import WebsocketCommunicator
   from django.contrib.auth import get_user_model
   from django.test import TestCase
   from rest_framework_simplejwt.tokens import AccessToken

   from config.asgi import application
   from notifications.models import Notification

   User = get_user_model()


   class UserConsumerSnapshotTests(TestCase):
       async def _connect(self, user):
           token = await database_sync_to_async(
               lambda: str(AccessToken.for_user(user)))()
           comm = WebsocketCommunicator(application, f"/ws/user/?token={token}")
           connected, _ = await comm.connect()
           self.assertTrue(connected)
           return comm

       async def test_first_frame_is_snapshot_with_unread_and_latest_id(self):
           user = await database_sync_to_async(User.objects.create_user)(
               username="snaptest", phone="+998900000091",
               role="worker", password="x")
           await database_sync_to_async(Notification.objects.create)(
               user=user, title="A", body="a")
           n2 = await database_sync_to_async(Notification.objects.create)(
               user=user, title="B", body="b")

           comm = await self._connect(user)
           frame = await comm.receive_json_from()
           self.assertEqual(
               frame, {"type": "snapshot", "unread": 2, "latest_id": n2.id})
           await comm.disconnect()

       async def test_snapshot_latest_id_null_when_no_notifications(self):
           user = await database_sync_to_async(User.objects.create_user)(
               username="snaptest2", phone="+998900000092",
               role="worker", password="x")
           comm = await self._connect(user)
           frame = await comm.receive_json_from()
           self.assertEqual(
               frame, {"type": "snapshot", "unread": 0, "latest_id": None})
           await comm.disconnect()

       async def test_snapshot_unread_excludes_read_notifications(self):
           from django.utils import timezone
           user = await database_sync_to_async(User.objects.create_user)(
               username="snaptest3", phone="+998900000093",
               role="worker", password="x")
           await database_sync_to_async(Notification.objects.create)(
               user=user, title="A", body="a", read_at=timezone.now())
           n2 = await database_sync_to_async(Notification.objects.create)(
               user=user, title="B", body="b")
           comm = await self._connect(user)
           frame = await comm.receive_json_from()
           self.assertEqual(
               frame, {"type": "snapshot", "unread": 1, "latest_id": n2.id})
           await comm.disconnect()
   ```
   Run: `.venv/bin/python manage.py test notifications.test_consumers -v 2`
   Expected fail: `AssertionError: {'type': 'connected'} != {'type': 'snapshot', 'unread': 2, 'latest_id': ...}`.

2. **Implement** — `backend/notifications/consumers.py`:
   ```python
   from channels.db import database_sync_to_async

   class UserConsumer(AsyncWebsocketConsumer):
       async def connect(self):
           self.user = self.scope.get("user")
           if self.user is None or not self.user.is_authenticated:
               await self.close(code=4401)
               return
           self.group_name = f"user_{self.user.id}"
           await self.channel_layer.group_add(self.group_name, self.channel_name)
           await self.accept()
           await self.send(text_data=json.dumps(await self._snapshot()))

       @database_sync_to_async
       def _snapshot(self):
           from .models import Notification
           qs = Notification.objects.filter(user=self.user)
           unread = qs.filter(read_at__isnull=True).count()
           latest_id = qs.order_by("-id").values_list("id", flat=True).first()
           return {"type": "snapshot", "unread": unread, "latest_id": latest_id}
   ```
   Remove the old `await self.send(text_data=json.dumps({"type": "connected"}))` line and its docstring comment about "handy for the UI to flip an indicator" (dead — no client consumer branches on it).

3. Run: `.venv/bin/python manage.py test notifications.test_consumers -v 2` → expect `OK`.
4. Run: `.venv/bin/python manage.py test notifications.test_channel_layer -v 2` → expect still `OK` (the discard-without-asserting-shape line in C12's test tolerates the frame-content change).
5. Run full backend suite: `.venv/bin/python manage.py test -v 2` → expect all green.
6. `git add backend/notifications/consumers.py backend/notifications/test_consumers.py`
   Commit: `feat(notifications): connect-time snapshot frame (unread + latest_id)`

---

### Task C14: Missed-event delta recovery (`since_id`) + snapshot-driven client resync

**Files:**
- `backend/notifications/views.py`
- `backend/notifications/test_views.py` (new)
- `mobile/lib/core/realtime.dart`
- `mobile/lib/providers/notifications_provider.dart`
- `mobile/test/core/realtime_service_test.dart` (existing test updated)
- `mobile/test/providers/notifications_provider_test.dart` (tests added)

**Interfaces:**

*Consumes* — `GET /api/notifications/?since_id=<id>` (new, optional query param on the existing `NotificationListView`). A non-integer/missing `since_id` falls through to today's unchanged behaviour (DRF `PageNumberPagination`, `{"count","next","previous","results"}`) — Task C15 replaces that fallback path with real cursor pagination; this task touches ONLY the `since_id` branch.

*Produces* — when `since_id` is a valid integer:
```
GET /api/notifications/?since_id=417
→ 200 {"results": [ {id, title, body, data, read_at, created_at}, ... ], "has_more": false}
```
- Rows with `id > since_id`, ordered `-id` (newest first — matches the list's existing newest-first convention so the client can prepend the whole array as-is).
- Capped at 200 rows; if the gap is larger, `has_more: true` (the client's fallback below treats this as "do a full reload instead of trusting a partial delta").
- `since_id` that isn't a parseable positive integer is treated as absent (silently ignored, not a 400) — offline clients running an older app build must not break.

*Client* — `mobile/lib/core/realtime.dart`:
```dart
class RealtimeEvent {
  ...
  final int? latestId; // NEW — parsed from j['latest_id']
  bool get isSnapshot => type == 'snapshot'; // NEW
}
```

`mobile/lib/providers/notifications_provider.dart`:
```dart
Future<void> loadDelta({required int sinceId}) async { ... } // NEW
```
Resync is now driven entirely by the `'snapshot'` frame (Task C13), not a blind `onReconnected` reload:
- `latest_id == null` (server has zero notifications) or `latest_id == items.first.id` (already caught up) → just adopt `unread` from the snapshot; no network call.
- `items` is empty locally (cold state) → `loadList(reset: true)` (nothing to diff against).
- `items.first.id < latest_id` → `loadDelta(sinceId: items.first.id)`, prepending de-duplicated results (`items = [...deduped, ...items]`).
- `loadDelta` failure (network error) → fallback to `loadList(reset: true)`, matching spec's "keep full reload as fallback".
- The bare `_realtime.onReconnected = () { refreshUnread(); loadList(reset: true); };` in the constructor is DELETED — it's fully superseded by the snapshot-driven path above (a stray no-op `onReconnected` would just be dead code).

**TDD steps:**

1. **Backend — failing test first.** Create `backend/notifications/test_views.py`:
   ```python
   from django.contrib.auth import get_user_model
   from django.urls import reverse
   from rest_framework.test import APITestCase

   from notifications.models import Notification

   User = get_user_model()


   class SinceIdDeltaTests(APITestCase):
       def setUp(self):
           self.user = User.objects.create_user(
               username="delta1", phone="+998900000094", role="worker",
               password="x")
           self.client.force_authenticate(self.user)
           self.notes = [
               Notification.objects.create(user=self.user, title=f"N{i}", body="b")
               for i in range(5)
           ]  # ids ascending N0..N4

       def test_since_id_returns_only_newer_ids_newest_first(self):
           cutoff = self.notes[1].id  # N0, N1 already seen
           resp = self.client.get(reverse("notifications"), {"since_id": cutoff})
           self.assertEqual(resp.status_code, 200)
           ids = [n["id"] for n in resp.data["results"]]
           expected = [n.id for n in reversed(self.notes[2:])]  # N4,N3,N2
           self.assertEqual(ids, expected)
           self.assertFalse(resp.data["has_more"])

       def test_since_id_excludes_other_users_notifications(self):
           other = User.objects.create_user(
               username="delta2", phone="+998900000095", role="worker",
               password="x")
           Notification.objects.create(user=other, title="Other", body="b")
           resp = self.client.get(
               reverse("notifications"), {"since_id": self.notes[0].id})
           ids = {n["id"] for n in resp.data["results"]}
           self.assertNotIn(
               Notification.objects.get(user=other).id, ids)

       def test_invalid_since_id_is_ignored_not_400(self):
           resp = self.client.get(reverse("notifications"), {"since_id": "abc"})
           self.assertEqual(resp.status_code, 200)
           # falls through to the existing DRF-paginated shape
           self.assertIn("results", resp.data)

       def test_since_id_caps_at_200_and_flags_has_more(self):
           Notification.objects.filter(user=self.user).delete()
           base = Notification.objects.create(user=self.user, title="base", body="b")
           for i in range(205):
               Notification.objects.create(user=self.user, title=f"x{i}", body="b")
           resp = self.client.get(reverse("notifications"), {"since_id": base.id})
           self.assertEqual(len(resp.data["results"]), 200)
           self.assertTrue(resp.data["has_more"])
   ```
   Run: `.venv/bin/python manage.py test notifications.test_views -v 2`
   Expected fail: `KeyError: 'has_more'` (the view doesn't branch on `since_id` yet — every request returns DRF's default `{count,next,previous,results}` shape).

2. **Backend implement** — `backend/notifications/views.py`, `NotificationListView`:
   ```python
   MAX_SINCE_RESULTS = 200

   class NotificationListView(generics.ListAPIView):
       serializer_class = NotificationSerializer
       permission_classes = [IsAuthenticated]

       def get_queryset(self):
           return Notification.objects.filter(user=self.request.user)

       def get(self, request, *args, **kwargs):
           since_id = self._parse_int(request.query_params.get("since_id"))
           if since_id is not None:
               qs = self.get_queryset().filter(id__gt=since_id).order_by("-id")
               rows = list(qs[: MAX_SINCE_RESULTS + 1])
               has_more = len(rows) > MAX_SINCE_RESULTS
               rows = rows[:MAX_SINCE_RESULTS]
               serializer = self.get_serializer(rows, many=True)
               return Response({"results": serializer.data, "has_more": has_more})
           return super().get(request, *args, **kwargs)

       @staticmethod
       def _parse_int(raw):
           try:
               return int(raw) if raw is not None else None
           except (TypeError, ValueError):
               return None
   ```
   (`Response` from `rest_framework.response`; `MAX_SINCE_RESULTS` module-level so the test can reference it if needed.)

3. Run: `.venv/bin/python manage.py test notifications.test_views -v 2` → expect `OK`.

4. **Client — failing test first.** Update `mobile/test/core/realtime_service_test.dart`'s existing test `'reconnect resyncs unread count and the notification list'`: the fake socket must now send a `snapshot` frame after the reconnect, using the existing `test/helpers/fake_socket.dart` helper `connector.channels[1].serverSends({"type": "snapshot", "unread": 3, "latest_id": 9})` (immediately after `connector.channels[1].readyCompleter.complete(); async.flushMicrotasks();`), before asserting on `calls`. Rewrite the assertions to match the NEW contract:
   - Reconnect with local `items` empty and snapshot `{"type":"snapshot","unread":3,"latest_id":9}` → expect `calls` contains `/api/notifications/` (full reload path, since local latest is unknown) but NOT `/api/notifications/unread-count/` (unread comes from the snapshot frame directly, no separate round trip).
   - `provider.unread == 3` after the snapshot is processed.
   Run: `flutter test test/core/realtime_service_test.dart`
   Expected fail: the OLD assertion `expect(calls, contains('/api/notifications/unread-count/'))` now fails because that call no longer happens (or the test hangs/mismatches because no snapshot frame is sent yet by the fake harness — whichever surfaces first, both indicate the resync path hasn't moved to being snapshot-driven).

5. Add new tests to `mobile/test/providers/notifications_provider_test.dart`:
   - `'snapshot with matching latest_id only updates unread, no network call'` — provider seeded with `items = [_note(9)]`, feed a synthetic `RealtimeEvent(type: 'snapshot', unread: 1, raw: {'latest_id': 9})` through the provider's event handling (construct via `RealtimeEvent.fromJson({'type':'snapshot','unread':1,'latest_id':9})`), assert `p.unread == 1` and the scripted `_ScriptedApi`'s `/notifications/` was NOT called.
   - `'snapshot with newer latest_id fetches delta and prepends de-duplicated'` — seed `items = [_note(9)]`, script `/notifications/` (with `since_id=9`) to return `[_note(11), _note(10)]`, feed snapshot `{unread: 3, latest_id: 11}`, assert `p.items.map((n)=>n.id) == [11, 10, 9]` and no duplicate 9.
   - `'delta fetch failure falls back to full reload'` — script the `since_id` call to throw, script the plain (no-param) call to return `[_note(20)]`, feed snapshot `{unread:1, latest_id: 20}` with local `items=[_note(9)]`, assert final `p.items == [_note(20)]`.

6. Implement `mobile/lib/core/realtime.dart`:
   ```dart
   class RealtimeEvent {
     RealtimeEvent({ ..., this.latestId });
     final int? latestId;
     bool get isSnapshot => type == 'snapshot';
     factory RealtimeEvent.fromJson(Map<String, dynamic> j) {
       ...
       return RealtimeEvent(
         ...,
         latestId: asInt(j['latest_id']),
         raw: j,
       );
     }
   }
   ```

7. Implement `mobile/lib/providers/notifications_provider.dart`:
   ```dart
   NotificationsProvider(this.api, {RealtimeService? realtime, PushService? push})
       : _realtime = realtime ?? RealtimeService(api),
         _push = push ?? PushService(api) {
     _realtimeSub = _realtime.events.listen(_onRealtimeEvent);
     // Resync is entirely snapshot-driven now (see _onSnapshot) — no blind
     // onReconnected reload.
   }

   void _onRealtimeEvent(RealtimeEvent e) {
     if (e.isSnapshot) {
       _onSnapshot(e);
       return;
     }
     if (!e.isNotification) return;
     ... // unchanged notification-frame handling from this point
   }

   void _onSnapshot(RealtimeEvent e) {
     if (e.unread != null) unread = e.unread!;
     final serverLatest = e.latestId;
     final localLatest = items.isNotEmpty ? items.first.id : null;
     if (serverLatest == null || serverLatest == localLatest) {
       notifyListeners();
       return;
     }
     if (localLatest == null) {
       loadList(reset: true);
       return;
     }
     notifyListeners();
     loadDelta(sinceId: localLatest);
   }

   Future<void> loadDelta({required int sinceId}) async {
     try {
       final data = await api.get('/notifications/', query: {'since_id': sinceId});
       final results = data is Map ? (data['results'] ?? data) : data;
       final fresh = (results as List)
           .map((j) => AppNotification.fromJson(j as Map<String, dynamic>))
           .toList();
       final existingIds = items.map((n) => n.id).toSet();
       final deduped = fresh.where((n) => !existingIds.contains(n.id)).toList();
       if (deduped.isNotEmpty) {
         items = [...deduped, ...items];
         notifyListeners();
       }
     } on ApiException catch (_) {
       await loadList(reset: true); // fallback per spec
     }
   }
   ```

8. Run: `flutter test test/core/realtime_service_test.dart test/providers/notifications_provider_test.dart` → expect `OK`.
9. Run full client suite: `flutter test` → expect all green.
10. Run full backend suite: `.venv/bin/python manage.py test -v 2` → expect all green.
11. `git add backend/notifications/views.py backend/notifications/test_views.py mobile/lib/core/realtime.dart mobile/lib/providers/notifications_provider.dart mobile/test/core/realtime_service_test.dart mobile/test/providers/notifications_provider_test.dart`
    Commit: `feat(notifications): since_id delta recovery + snapshot-driven client resync`

---

### Task C15: Cursor pagination + server-authoritative unread everywhere + composite index

**Files:**
- `backend/notifications/views.py`
- `backend/notifications/models.py`
- `backend/notifications/migrations/0002_notification_user_read_at_idx.py` (new, via `makemigrations`)
- `backend/notifications/test_views.py`
- `mobile/lib/providers/notifications_provider.dart`
- `mobile/lib/screens/notifications_screen.dart`
- `mobile/test/providers/notifications_provider_test.dart`
- `mobile/test/screens/notifications_screen_test.dart`

**Interfaces:**

*Consumes* — `GET /api/notifications/?before_id=<id>` (new). `since_id` (Task C14) still wins if both are present. No params → first page.

*Produces* — this REPLACES the `super().get()` fallback branch added in C14 (which relied on DRF's `PageNumberPagination`). The base/`before_id` path now returns the SAME custom envelope as the `since_id` path, so callers only ever see one response shape:
```
GET /api/notifications/                    → newest PAGE_SIZE (20) rows, has_more computed by an over-fetch-by-one.
GET /api/notifications/?before_id=205      → rows with id < 205, ordered -id, PAGE_SIZE rows, has_more likewise.
```
```
200 {"results": [ {id, title, body, data, read_at, created_at}, ... ], "has_more": <bool>}
```
`pagination_class = None` on `NotificationListView` (DRF's global `PageNumberPagination` no longer applies to this view; every other endpoint using the global default is untouched). The client already only reads `data['results']` (see `mobile/lib/providers/notifications_provider.dart:loadList`), so this is a non-breaking envelope change for the app; it IS a breaking change to the raw HTTP contract (old `{count,next,previous,results}` shape is gone) — noted for anyone hitting the endpoint outside the app (e.g. admin tooling), of which there is none today.

*Mark-read responses* become explicitly server-authoritative:
```
POST /api/notifications/<id>/read/   → 200 {id, title, body, data, read_at, created_at, "unread": <int>}
POST /api/notifications/read-all/    → 200 {"status": "ok", "unread": 0}
```
`unread` is the FRESH `Notification.objects.filter(user=request.user, read_at__isnull=True).count()` computed after the write, in the same request — the client sets `unread` FROM this field instead of local `-1`/`=0` arithmetic.

*Realtime frame handling* — the `else { unread += 1; }` guess in `_onRealtimeEvent` (for a `'notification'` frame that's somehow missing `unread`) is replaced with `else { refreshUnread(); }` — never guess locally, always re-ask the server.

*DB index* — `Notification.Meta.indexes = [models.Index(fields=["user", "read_at"], name="notif_user_readat_idx")]`, added via a plain `makemigrations`.

*Client infinite scroll* — `NotificationsProvider` gains:
```dart
bool hasMore = true;
bool loadingMore = false;
Future<void> loadMore() async { ... } // GET ?before_id=items.last.id, appends to the END
```
`NotificationsScreen` wraps its `ListView` with a `ScrollController`, calling `loadMore()` when the scroll position is within ~200px of the max extent and `!loadingMore && hasMore`, showing a small trailing loading row while `loadingMore` is true.

**TDD steps:**

1. **Backend — failing test first.** Extend `backend/notifications/test_views.py`:
   ```python
   class CursorPaginationTests(APITestCase):
       def setUp(self):
           self.user = User.objects.create_user(
               username="cursor1", phone="+998900000096", role="worker",
               password="x")
           self.client.force_authenticate(self.user)
           self.notes = [
               Notification.objects.create(user=self.user, title=f"N{i}", body="b")
               for i in range(25)
           ]  # ids ascending N0..N24

       def test_base_call_returns_newest_page_size_newest_first(self):
           resp = self.client.get(reverse("notifications"))
           ids = [n["id"] for n in resp.data["results"]]
           expected = [n.id for n in reversed(self.notes[-20:])]
           self.assertEqual(ids, expected)
           self.assertTrue(resp.data["has_more"])

       def test_before_id_returns_older_page_and_has_more_false_at_end(self):
           cursor = self.notes[5].id  # N5 -> want N0..N4 (5 rows)
           resp = self.client.get(reverse("notifications"), {"before_id": cursor})
           ids = [n["id"] for n in resp.data["results"]]
           expected = [n.id for n in reversed(self.notes[:5])]
           self.assertEqual(ids, expected)
           self.assertFalse(resp.data["has_more"])


   class MarkReadUnreadFieldTests(APITestCase):
       def setUp(self):
           self.user = User.objects.create_user(
               username="markread1", phone="+998900000097", role="worker",
               password="x")
           self.client.force_authenticate(self.user)
           self.n1 = Notification.objects.create(user=self.user, title="A", body="a")
           self.n2 = Notification.objects.create(user=self.user, title="B", body="b")

       def test_mark_one_read_response_includes_fresh_unread(self):
           resp = self.client.post(
               reverse("notification-read", args=[self.n1.id]))
           self.assertEqual(resp.data["unread"], 1)

       def test_mark_all_read_response_includes_zero_unread(self):
           resp = self.client.post(reverse("notifications-read-all"))
           self.assertEqual(resp.data, {"status": "ok", "unread": 0})
   ```
   Run: `.venv/bin/python manage.py test notifications.test_views -v 2`
   Expected fail: `test_base_call_returns_newest_page_size_newest_first` — `KeyError: 'has_more'` (base call still goes through the old `super().get()` → DRF paginated shape from C14); `test_mark_one_read_response_includes_fresh_unread` — `KeyError: 'unread'`.

2. **Backend implement** — `backend/notifications/views.py`:
   ```python
   PAGE_SIZE = 20

   class NotificationListView(generics.ListAPIView):
       serializer_class = NotificationSerializer
       permission_classes = [IsAuthenticated]
       pagination_class = None

       def get_queryset(self):
           return Notification.objects.filter(user=self.request.user)

       def get(self, request, *args, **kwargs):
           since_id = self._parse_int(request.query_params.get("since_id"))
           if since_id is not None:
               return self._since_response(since_id)
           before_id = self._parse_int(request.query_params.get("before_id"))
           qs = self.get_queryset().order_by("-id")
           if before_id is not None:
               qs = qs.filter(id__lt=before_id)
           rows = list(qs[: PAGE_SIZE + 1])
           has_more = len(rows) > PAGE_SIZE
           rows = rows[:PAGE_SIZE]
           serializer = self.get_serializer(rows, many=True)
           return Response({"results": serializer.data, "has_more": has_more})

       def _since_response(self, since_id):
           qs = self.get_queryset().filter(id__gt=since_id).order_by("-id")
           rows = list(qs[: MAX_SINCE_RESULTS + 1])
           has_more = len(rows) > MAX_SINCE_RESULTS
           rows = rows[:MAX_SINCE_RESULTS]
           serializer = self.get_serializer(rows, many=True)
           return Response({"results": serializer.data, "has_more": has_more})

       @staticmethod
       def _parse_int(raw):
           try:
               return int(raw) if raw is not None else None
           except (TypeError, ValueError):
               return None
   ```
   (Removes the `super().get(request, *args, **kwargs)` fallback from C14 — folded into the explicit `before_id`/base branch above.)

   `MarkOneNotificationReadView.post`:
   ```python
   def post(self, request, pk=None):
       from django.utils import timezone
       try:
           n = Notification.objects.get(pk=pk, user=request.user)
       except Notification.DoesNotExist:
           return Response(status=status.HTTP_404_NOT_FOUND)
       if n.read_at is None:
           n.read_at = timezone.now()
           n.save(update_fields=["read_at"])
       unread = Notification.objects.filter(
           user=request.user, read_at__isnull=True).count()
       return Response({**NotificationSerializer(n).data, "unread": unread})
   ```
   `MarkNotificationsReadView.post`:
   ```python
   def post(self, request):
       from django.utils import timezone
       Notification.objects.filter(
           user=request.user, read_at__isnull=True
       ).update(read_at=timezone.now())
       return Response({"status": "ok", "unread": 0})
   ```

   `backend/notifications/models.py` — add to `Notification.Meta`:
   ```python
   class Meta:
       ordering = ["-created_at"]
       indexes = [models.Index(fields=["user", "read_at"], name="notif_user_readat_idx")]
   ```
   Run: `.venv/bin/python manage.py makemigrations notifications` → produces `notifications/migrations/0002_notification_user_read_at_idx.py`.

3. Run: `.venv/bin/python manage.py test notifications.test_views -v 2` → expect `OK` (all of C14's and C15's tests).
4. Run: `.venv/bin/python manage.py makemigrations --check --dry-run` → expect exit 0 / "No changes detected" (migration captured everything).

5. **Client — failing test first.** Add to `mobile/test/providers/notifications_provider_test.dart`:
   ```dart
   test('markRead sets unread from the server response, not local arithmetic',
       () async {
     final api = _ScriptedApi()..listResponse = [_note(1), _note(2)];
     api.markReadUnread = 7; // scripted: server says 7 remain, NOT items.length-1
     final p = NotificationsProvider(api);
     addTearDown(p.dispose);
     await p.loadList();
     await p.markRead(1);
     expect(p.unread, 7);
   });

   test('_onRealtimeEvent with no unread field calls refreshUnread instead of guessing',
       () async {
     final api = _ScriptedApi();
     api.unreadCountResponse = 4;
     final p = NotificationsProvider(api);
     addTearDown(p.dispose);
     p.unread = 0;
     // feed a notification frame with no 'unread' key
     final event = RealtimeEvent.fromJson({
       'type': 'notification',
       'notification': _note(9),
     });
     p.debugHandleRealtimeEvent(event); // test seam, see below
     await Future.delayed(Duration.zero);
     expect(p.unread, 4); // came from refreshUnread(), not a += 1 guess
   });

   test('loadMore appends an older page and respects has_more', () async {
     final api = _ScriptedApi()..listResponse = [_note(20)];
     final p = NotificationsProvider(api);
     addTearDown(p.dispose);
     await p.loadList(); // items = [20]
     api.beforeIdResponse = {'results': [_note(19)], 'has_more': false};
     await p.loadMore();
     expect(p.items.map((n) => n.id), [20, 19]);
     expect(p.hasMore, isFalse);
   });
   ```
   Extend `_ScriptedApi` in the same file with `markReadUnread`, `unreadCountResponse`, `beforeIdResponse` fields wired into its `get`/`post` overrides, and a small `debugHandleRealtimeEvent` seam (`@visibleForTesting void debugHandleRealtimeEvent(RealtimeEvent e) => _onRealtimeEvent(e);` on `NotificationsProvider`) since `_onRealtimeEvent` is otherwise only reachable via the real socket stream.
   Run: `flutter test test/providers/notifications_provider_test.dart`
   Expected fail: `debugHandleRealtimeEvent` undefined / `loadMore` undefined / `p.unread` mismatches (still `-1`-style local arithmetic).

6. Implement `mobile/lib/providers/notifications_provider.dart`:
   ```dart
   @visibleForTesting
   void debugHandleRealtimeEvent(RealtimeEvent e) => _onRealtimeEvent(e);

   void _onRealtimeEvent(RealtimeEvent e) {
     if (e.isSnapshot) { _onSnapshot(e); return; }
     if (!e.isNotification) return;
     if (e.unread != null) {
       unread = e.unread!;
     } else {
       refreshUnread(); // never guess locally — ask the server
     }
     ... // prepend-to-items + _showBanner unchanged
   }

   Future<void> markRead(int id) async {
     final data = await api.post('/notifications/$id/read/');
     items = [
       for (final n in items)
         n.id == id && !n.isRead ? n.copyWith(readAt: DateTime.now()) : n,
     ];
     if (data is Map && data['unread'] != null) unread = data['unread'] as int;
     notifyListeners();
   }

   Future<void> markAllRead() async {
     final data = await api.post('/notifications/read-all/');
     items = [for (final n in items) n.isRead ? n : n.copyWith(readAt: DateTime.now())];
     unread = (data is Map ? data['unread'] as int? : null) ?? 0;
     notifyListeners();
   }

   bool hasMore = true;
   bool loadingMore = false;

   Future<void> loadMore() async {
     if (loadingMore || !hasMore || items.isEmpty) return;
     loadingMore = true;
     notifyListeners();
     try {
       final data = await api.get('/notifications/',
           query: {'before_id': items.last.id});
       final results = (data is Map ? data['results'] : data) as List;
       final older = results
           .map((j) => AppNotification.fromJson(j as Map<String, dynamic>))
           .toList();
       items = [...items, ...older];
       hasMore = data is Map ? (data['has_more'] as bool? ?? false) : false;
     } on ApiException catch (_) {
       // leave hasMore as-is; the user can retry by scrolling again
     } finally {
       loadingMore = false;
       notifyListeners();
     }
   }
   ```

7. Run: `flutter test test/providers/notifications_provider_test.dart` → expect `OK`.

8. **Widget test** — add to `mobile/test/screens/notifications_screen_test.dart`: `'scrolling near the bottom triggers loadMore'` — pump `NotificationsScreen` with a `FakeNotificationsProvider` extended with `hasMore = true` and a `loadMoreCalls` counter overriding `loadMore()`, drag/scroll the `ListView` to near its max extent via `tester.drag(find.byType(ListView), const Offset(0, -3000)); await tester.pump();`, assert `provider.loadMoreCalls >= 1`.
   Implement in `mobile/lib/screens/notifications_screen.dart`: add a `ScrollController`, listener that calls `context.read<NotificationsProvider>().loadMore()` within 200px of `maxScrollExtent`, and a trailing footer row (small `CircularProgressIndicator`, token-colored) shown when `p.loadingMore`.
   Run: `flutter test test/screens/notifications_screen_test.dart` → expect `OK`.

9. Run full client suite: `flutter test` → expect all green.
10. Run full backend suite: `.venv/bin/python manage.py test -v 2` → expect all green.
11. `git add backend/notifications/views.py backend/notifications/models.py backend/notifications/migrations/0002_notification_user_read_at_idx.py backend/notifications/test_views.py mobile/lib/providers/notifications_provider.dart mobile/lib/screens/notifications_screen.dart mobile/test/providers/notifications_provider_test.dart mobile/test/screens/notifications_screen_test.dart`
    Commit: `feat(notifications): cursor pagination + server-authoritative unread + composite index`

---

### Task C16: Chat badge from per-conversation unread

**Coordination note (C11):** workstream "backend-send" Task C11 stops `chat/services.py` → `notifications.services.notify_new_message` from writing a per-message `Notification` row (it currently does, via `push()`, and that's also what feeds today's `NotificationBell` badge + WS `'notification'` frame for `data.type == "chat"`). This task builds the REPLACEMENT unread source (per-conversation `Message.read_at`, already tracked and already zeroed by the existing mark-as-read-on-GET side effect in `chat/views.py:MessageListCreateView.get_queryset`) so the Chat tab badge does not depend on the soon-to-be-removed `Notification` rows at all — it is a pure `Message`-table read. **No ordering dependency**: this task can land before, after, or interleaved with C11 safely. The only transitional artifact: until C11 lands, a new chat message still ALSO creates a `Notification` row (today's behaviour), so the general bell (`NotificationBell`) and the new Chat-tab badge will both light up for the same message — expected, harmless double-signalling that disappears the moment C11 stops writing that row.

**Files:**
- `backend/chat/serializers.py`
- `backend/chat/views.py`
- `backend/chat/urls.py`
- `backend/chat/test_views.py` (new)
- `mobile/lib/models/chat.dart`
- `mobile/lib/providers/chat_unread_provider.dart` (new)
- `mobile/lib/main.dart`
- `mobile/lib/screens/inbox_screen.dart`
- `mobile/lib/screens/home_screen.dart`
- `mobile/test/providers/chat_unread_provider_test.dart` (new)
- `mobile/test/screens/inbox_screen_test.dart`

**Interfaces:**

*Consumes:* nothing new server-side beyond `request.user` on the existing `GET /api/conversations/` and a new `GET /api/conversations/unread-count/`.

*Produces* — `ConversationSerializer` gains `unread_count`:
```
GET /api/conversations/
→ [{ "id", "job", "participants", "created_at", "last_message_at", "last_message",
     "unread_count": <int> }, ...]
```
`unread_count` = count of that conversation's `Message` rows with `read_at IS NULL` and `sender_id != request.user.id` (annotated on the queryset with `Count(..., filter=Q(...))`, not an N+1 per-row query).

New endpoint for the nav-level badge:
```
GET /api/conversations/unread-count/
→ 200 {"unread": <int>}
```
= `Message.objects.filter(conversation__participants=request.user, read_at__isnull=True).exclude(sender=request.user).count()` — the sum across all of the user's conversations (mirrors `NotificationUnreadCountView`'s shape/pattern exactly).

*Client* — `Conversation` model gains `unreadCount` (`j['unread_count'] as int? ?? 0`, defaulting to 0 for any payload predating this task, e.g. cached snapshots).

New `ChatUnreadProvider` (mirrors `NotificationsProvider`'s polling shape, deliberately REST-poll-based rather than WS-event-based — after C11 there is no reliable chat WS "notification" event to hook):
```dart
class ChatUnreadProvider extends ChangeNotifier {
  ChatUnreadProvider(this.api);
  final ApiClient api;
  int unread = 0;
  Timer? _poll;
  Future<void> refresh() async { ... } // GET /conversations/unread-count/
  void startPolling({Duration interval = const Duration(seconds: 30)}) { ... }
  void stopPolling() { ... }
}
```
Wired into `mobile/lib/main.dart` at the SAME four lifecycle points `NotificationsProvider.startPolling`/`stopPolling` already use (`_syncRealtimeToAuth`, `_onPause`, `_onResume`, plus registered in the top-level `MultiProvider`) — no new lifecycle plumbing invented, it rides the existing auth-driven wiring from Phase A (§5).

`InboxScreen` shows each tile's `conv.unreadCount` as a small numeric badge, and calls `context.read<ChatUnreadProvider>().refresh()` after `_load()` succeeds AND after returning from a pushed `ChatScreen` (since opening a conversation zeroes it server-side via the existing GET-marks-read behaviour). `HomeScreen`'s Chat `NavigationDestination` icon is wrapped in Flutter's built-in `Badge.count(count: chatUnread, isLabelVisible: chatUnread > 0, child: Icon(...))` reading `context.watch<ChatUnreadProvider>().unread`.

**No new ARB strings**: the badge is a bare numeric count (same convention as `NotificationBell`'s existing red-dot badge, which also carries no localized text) — no `flutter gen-l10n` run needed for this task.

**TDD steps:**

1. **Backend — failing test first.** Create `backend/chat/test_views.py`:
   ```python
   from django.contrib.auth import get_user_model
   from django.urls import reverse
   from rest_framework.test import APITestCase

   from accounts.models import Category, HirerProfile, Role, WorkerProfile
   from jobs import services as job_services
   from chat import services as chat_services
   from chat.models import Conversation, Message

   User = get_user_model()


   class ConversationUnreadTests(APITestCase):
       def setUp(self):
           self.category = Category.objects.create(name="Cleaning")
           self.hirer_user = User.objects.create_user(
               username="chirer1", phone="+998900000098", role=Role.HIRER,
               password="x")
           self.hirer = HirerProfile.objects.get(user=self.hirer_user)
           self.worker_user = User.objects.create_user(
               username="cworker1", phone="+998900000099", role=Role.WORKER,
               password="x")
           self.worker = WorkerProfile.objects.get(user=self.worker_user)
           self.job = job_services.post_job(
               hirer=self.hirer, category=self.category, title="Clean flat",
               city="Tashkent", days=1)
           # Created directly via the ORM (not get_or_create_conversation,
           # which requires the worker to already have an application on the
           # job) — this test only needs an existing conversation + messages,
           # not the apply-flow permission rules exercised elsewhere.
           self.conversation = Conversation.objects.create(job=self.job)
           self.conversation.participants.add(self.hirer_user, self.worker_user)
           chat_services.post_message(
               conversation=self.conversation, sender=self.worker_user, text="hi")
           chat_services.post_message(
               conversation=self.conversation, sender=self.worker_user, text="hi2")
           self.client.force_authenticate(self.hirer_user)

       def test_conversation_list_annotates_unread_count_for_recipient(self):
           resp = self.client.get(reverse("conversations"))
           self.assertEqual(resp.data[0]["unread_count"], 2)

       def test_sender_sees_zero_unread_for_their_own_conversation(self):
           self.client.force_authenticate(self.worker_user)
           resp = self.client.get(reverse("conversations"))
           self.assertEqual(resp.data[0]["unread_count"], 0)

       def test_unread_count_endpoint_sums_across_conversations(self):
           resp = self.client.get(reverse("conversations-unread-count"))
           self.assertEqual(resp.data, {"unread": 2})

       def test_reading_a_conversation_zeroes_its_unread_count(self):
           # GET the messages endpoint — existing mark-as-read side effect.
           self.client.get(
               reverse("messages", args=[self.conversation.id]))
           resp = self.client.get(reverse("conversations"))
           self.assertEqual(resp.data[0]["unread_count"], 0)
           resp2 = self.client.get(reverse("conversations-unread-count"))
           self.assertEqual(resp2.data, {"unread": 0})
   ```
   Run: `.venv/bin/python manage.py test chat.test_views -v 2`
   Expected fail: `KeyError: 'unread_count'` (serializer field doesn't exist yet) and `NoReverseMatch: 'conversations-unread-count' is not a registered namespace` (URL doesn't exist yet).

2. **Backend implement:**
   `backend/chat/serializers.py`:
   ```python
   class ConversationSerializer(serializers.ModelSerializer):
       last_message = serializers.SerializerMethodField()
       unread_count = serializers.IntegerField(read_only=True)

       class Meta:
           model = Conversation
           fields = ("id", "job", "participants", "created_at", "last_message_at",
                     "last_message", "unread_count")
       ...
   ```
   `backend/chat/views.py`:
   ```python
   from django.db.models import Count, Q

   class ConversationListView(generics.ListAPIView):
       serializer_class = ConversationSerializer
       permission_classes = [IsAuthenticated]

       def get_queryset(self):
           user = self.request.user
           return (
               Conversation.objects.filter(participants=user)
               .annotate(unread_count=Count(
                   "messages",
                   filter=Q(messages__read_at__isnull=True) & ~Q(messages__sender=user),
               ))
               .prefetch_related("messages")
               .distinct()
           )


   class ConversationUnreadCountView(APIView):
       permission_classes = [IsAuthenticated]

       def get(self, request):
           count = Message.objects.filter(
               conversation__participants=request.user, read_at__isnull=True,
           ).exclude(sender=request.user).count()
           return Response({"unread": count})
   ```
   `backend/chat/urls.py`:
   ```python
   path("conversations/unread-count/", ConversationUnreadCountView.as_view(),
        name="conversations-unread-count"),
   ```
   (add above/alongside the existing `conversations/` and `conversations/<int:conversation_id>/messages/` entries — no route-order conflict, `unread-count` never matches the `<int:conversation_id>` int converter).

3. Run: `.venv/bin/python manage.py test chat.test_views -v 2` → expect `OK`.

4. **Client — failing test first.** Create `mobile/test/providers/chat_unread_provider_test.dart`:
   ```dart
   import 'package:fake_async/fake_async.dart';
   import 'package:flutter_test/flutter_test.dart';
   import 'package:terrajobs/core/api_client.dart';
   import 'package:terrajobs/providers/chat_unread_provider.dart';

   import '../helpers/test_stubs.dart';

   class _ScriptedApi extends ApiClient {
     _ScriptedApi() : super(FakeTokenStore());
     int unread = 0;
     @override
     Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
       if (path == '/conversations/unread-count/') return {'unread': unread};
       return <dynamic>[];
     }
   }

   void main() {
     test('refresh reads unread from the server', () async {
       final api = _ScriptedApi()..unread = 5;
       final p = ChatUnreadProvider(api);
       addTearDown(p.dispose);
       await p.refresh();
       expect(p.unread, 5);
     });

     test('startPolling refreshes immediately then on interval', () {
       fakeAsync((async) {
         final api = _ScriptedApi()..unread = 2;
         final p = ChatUnreadProvider(api);
         p.startPolling(interval: const Duration(seconds: 10));
         async.flushMicrotasks();
         expect(p.unread, 2);
         api.unread = 9;
         async.elapse(const Duration(seconds: 11));
         expect(p.unread, 9);
         p.dispose();
       });
     });
   }
   ```
   Run: `flutter test test/providers/chat_unread_provider_test.dart`
   Expected fail: compile error — `package:terrajobs/providers/chat_unread_provider.dart` doesn't exist.

5. Implement `mobile/lib/providers/chat_unread_provider.dart`:
   ```dart
   import 'dart:async';
   import 'package:flutter/foundation.dart';
   import '../core/api_client.dart';

   /// Total unread chat-message count across all of the user's conversations,
   /// for the Chat tab nav badge. Deliberately REST-poll-based, not tied to
   /// the notification websocket — after backend Task C11 stops writing a
   /// Notification row per chat message, that WS channel no longer carries
   /// chat events at all, so this must stand on its own.
   class ChatUnreadProvider extends ChangeNotifier {
     ChatUnreadProvider(this.api);
     final ApiClient api;
     int unread = 0;
     Timer? _poll;

     Future<void> refresh() async {
       try {
         final data = await api.get('/conversations/unread-count/');
         unread = (data is Map ? data['unread'] as int? : null) ?? 0;
         notifyListeners();
       } catch (_) {
         // best-effort, same contract as NotificationsProvider.refreshUnread
       }
     }

     void startPolling({Duration interval = const Duration(seconds: 30)}) {
       _poll?.cancel();
       refresh();
       _poll = Timer.periodic(interval, (_) => refresh());
     }

     void stopPolling() {
       _poll?.cancel();
       _poll = null;
     }

     @override
     void dispose() {
       stopPolling();
       super.dispose();
     }
   }
   ```

6. Run: `flutter test test/providers/chat_unread_provider_test.dart` → expect `OK`.

7. Update `mobile/lib/models/chat.dart` — `Conversation` gains `unreadCount`:
   ```dart
   Conversation({ ..., this.unreadCount = 0 });
   final int unreadCount;
   factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
         ...,
         unreadCount: j['unread_count'] as int? ?? 0,
       );
   ```

8. Wire into `mobile/lib/main.dart`:
   - `final chatUnread = ChatUnreadProvider(api);` next to `notifications`.
   - `ChangeNotifierProvider<ChatUnreadProvider>.value(value: chatUnread)` in `MultiProvider.providers`.
   - `_syncRealtimeToAuth`: alongside `_notifications.startPolling()` add `_chatUnread.startPolling()`; alongside `_notifications.stopPolling()`/`pauseRealtime()` add `_chatUnread.stopPolling()`.
   - `_onPause`/`_onResume`: same pairing as the existing `_notifications.stopPolling()`/`startPolling()` calls.
   - `beforeLogout`: add `chatUnread.stopPolling();` next to `notifications.stopPolling();`.

9. **Widget test — failing test first.** Extend `mobile/test/screens/inbox_screen_test.dart`: add `'conversation tile shows unread badge and clears after opening'` — pump `InboxScreen` with a conversation JSON that includes `"unread_count": 3`, assert `find.text('3')` renders on the tile; tap the tile (pushes `ChatScreen`), pop back, assert the inbox re-fetches (`_load` + `ChatUnreadProvider.refresh()` both called — wire a fake `ChatUnreadProvider` with a `refreshCalls` counter into the widget tree via `ChangeNotifierProvider<ChatUnreadProvider>.value`).
   Run: `flutter test test/screens/inbox_screen_test.dart`
   Expected fail: `find.text('3')` finds nothing (no badge rendered yet); `ChatUnreadProvider` not provided in the test tree → `ProviderNotFoundException`.

10. Implement in `mobile/lib/screens/inbox_screen.dart`:
    - `_ConversationTile` renders a small trailing badge when `conversation.unreadCount > 0` (numeric `Text('${conversation.unreadCount}')` in a token-colored pill, same visual family as `NotificationBell`'s badge).
    - `_load()` success calls `if (mounted) context.read<ChatUnreadProvider>().refresh();`.
    - `_openConversation` becomes `Future<void>` and does `await Navigator.of(context).push(...); if (mounted) { context.read<ChatUnreadProvider>().refresh(); _load(); }` on return.

11. Implement in `mobile/lib/screens/home_screen.dart`: wrap the Chat tab's `NavigationDestination.icon`/`.selectedIcon` in `Badge.count(count: context.watch<ChatUnreadProvider>().unread, isLabelVisible: chatUnread > 0, child: ...)` for both the worker and hirer destination lists (two call sites, mirroring the existing duplicated worker/hirer `NavigationDestination` blocks).

12. Run: `flutter test test/screens/inbox_screen_test.dart` → expect `OK`.
13. Run full client suite: `flutter test` → expect all green.
14. Run full backend suite: `.venv/bin/python manage.py test -v 2` → expect all green.
15. `git add backend/chat/serializers.py backend/chat/views.py backend/chat/urls.py backend/chat/test_views.py mobile/lib/models/chat.dart mobile/lib/providers/chat_unread_provider.dart mobile/lib/main.dart mobile/lib/screens/inbox_screen.dart mobile/lib/screens/home_screen.dart mobile/test/providers/chat_unread_provider_test.dart mobile/test/screens/inbox_screen_test.dart`
    Commit: `feat(chat): per-conversation unread annotation + chat tab badge`
