# TerraJobs Phase F — Trust & Profile cluster

> Executed via subagent-driven-development on `master` (owner approved). Owner request cluster "Ishonch: rating + profil" chosen 2026-07-09. Items: #1 ratings+history visibility, #5 profile photo+name, #10 worker skills/about visible to hirer, #11 proof photos in hirer detail + proof/rating mandatory (admin toggle).

**Grounding:** the trust backend is mostly DONE already (Explore map 2026-07-10). Reviews (create/read/average), proof photos (`JobPhoto` ImageField, serialized into `JobDetailSerializer.work_days[].photos[].image`), name edit (`PATCH /api/me/`), and worker skills/bio (`WorkerDetailSerializer`) all exist. Media infra (Pillow, `MEDIA_ROOT/URL`, dev serving, absolute URLs via request context) works. This cluster is therefore **mobile-heavy** + two net-new backend pieces (admin config, profile avatar).

## LOCKED CROSS-WORKSTREAM CONTRACTS (override any divergent task-body wording)

1. **App config endpoint** = `GET /api/config/` → `{"proof_required": <bool>, "rating_required": <bool>}` (auth required; safe to call anytime). Backed by a singleton `AppSettings` row (defaults: both `True`). Client `ApiClient` prepends `/api`, so the client GETs `/config/`. A `ConfigProvider` caches it; screens read `proofRequired`/`ratingRequired`.
2. **Profile avatar**: field `avatar = ImageField(upload_to="avatars/%Y/%m/", null=True, blank=True)` on the **User** model (covers both roles). Upload = `POST /api/me/avatar/`, multipart, file field name **`image`**, returns the updated `UserSerializer`. Clear = `DELETE /api/me/avatar/` (→ avatar null). Serializer key **`avatar`** = absolute URL or null, present on `UserSerializer` AND `WorkerDetailSerializer`. Mobile uses the URL verbatim (backend returns absolute).
3. **Review create** (already built server-side — DO NOT rebuild): `POST /api/reviews/` body `{"job": <id>, "subject": <user_id>, "rating": 1..5, "comment": "<str>"}`; author = `request.user`; server rejects unless `job.status == COMPLETED` and author is one of the two job parties and subject != author. Read (exists): `GET /api/reviews/?subject=<user_id>[&job=<id>]`. Averages live on `WorkerProfile/HirerProfile.rating_avg|rating_count` (auto via signals) and in `WorkerDetailSerializer.recent_reviews`.
4. **Proof photos** (already serialized — mobile-only gap): `GET /api/jobs/<id>/` → `work_days[].photos[]` where each photo = `{id, image (absolute URL), caption, taken_at, ...}`. Mobile must parse `photos` into `JobDay` (currently dropped) and render them to the hirer.
5. **Worker skills** (already serialized): `WorkerDetailSerializer.categories` = list of `{id, name}`. Mobile shows bio+reviews already; must also render skills.
6. **rating_required semantics**: server CANNOT force a user to rate. `proof_required` IS server-enforced (reject the photo-less day-done path when true); `rating_required` is advisory — the client makes the post-completion rating prompt blocking/mandatory when true.

## Tasks

| # | Task | Area | Dep |
|---|------|------|-----|
| F1 | `AppSettings` singleton (proof_required, rating_required) + Django admin + `GET /api/config/` + proof-required enforcement in the day-done flow | Backend | — |
| F2 | User `avatar` ImageField + `POST/DELETE /api/me/avatar/` (multipart) + expose in UserSerializer/WorkerDetailSerializer + migration | Backend | — |
| F3 | Mobile review-create flow (#1): Review model, `submitReview` provider (POST /reviews/), star+comment sheet, post-completion prompt on hirer's completed-job detail (mandatory when `rating_required`), + l10n uz/ru/en | Mobile | F1 |
| F4 | Mobile proof-photo display (#11): `JobPhoto` model, parse `photos` in `JobDay.fromJson`, reusable network-image widget (loading/error), thumbnail row + full-screen gallery in `days_section.dart` (hirer sees proof) | Mobile | — |
| F5 | Mobile profile photo + name edit (#5): parse `avatar`+`last_name` in AppUser, `updateMe(firstName,lastName)` provider (PATCH /me/), avatar upload via image_picker→`/me/avatar/`, display avatar (network image) replacing initials in profile_screen + worker_history + inbox/anywhere, edit UI for name+photo | Mobile | F2 |
| F6 | Mobile worker-skills display (#10): render `categories`/skills chips on the hirer's worker view (`worker_history_screen`), from already-served data; also surface worker rating/history where the hirer views a worker | Mobile | — |

**Execution order:** F1 + F2 (backend, file-disjoint → parallel) → then F3 (needs F1 config), F5 (needs F2 avatar), and F4 + F6 (independent) can run once mobile is free. Per-task: implement → review → fix, scoped `git add`, ARB ×3 real uz/ru + `flutter gen-l10n`, `flutter analyze` + `flutter test` green, backend `manage.py test` green. Block review at the end. **History visibility (#1)**: worker's own history + hirer viewing a worker's history/rating are largely served already (`recent_jobs`, `recent_reviews`, `rating_avg`); F6 + F3 close the display/creation gaps — verify both roles can see ratings+history during the block review.
