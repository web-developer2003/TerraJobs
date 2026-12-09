# TerraJobs usability test (n = 5): protocol

Written on 9 December 2026, **before any session has run**. The tasks and metrics below are fixed
here. If anything changes after the first session, report both the original and the changed
version, and say why it changed.

Participant materials, in Uzbek (consent, guide, role cards, questionnaire):
[`participant-pack.uz.html`](participant-pack.uz.html).

## 1. What this test is for, and what it is not

**Purpose.** Check whether people using TerraJobs for the first time can complete the core job
loop without help, and find the usability problems to fix before a field pilot. The loop is:
register, post, apply, offer and accept, chat, start, upload day proof, confirm, rate.

**This is a formative usability test, not the evaluation in the paper.** The participants are five
of the researcher's friends. They are students, and they role-play hirers and workers. So the test
says nothing about:

- time-to-hire, travel or waiting in real day-labour markets (RQ1);
- ledger correctness under retries and concurrency (RQ2), which objective O2 tests in code;
- how real hirers choose between applicants (RQ3).

Report it as what it is, for example: *"In a formative usability test, five student participants
role-played two hirers and three workers; k of 5 completed every task unaided; median SUS was …"*.
Do not report it as user adoption or real usage.

## 2. Participants and roles

- Five adults (18 or older), each with their own Android phone. All five are friends of the
  researcher, so this is a convenience sample; state that as a limitation.
- Roles, assigned before the session:
  - **H1** and **H2** are hirers.
  - **W1**, **W2** and **W3** are workers.
- In all notes and results, participants are **P1–P5**, never names. The list that links names to
  P-numbers stays on paper with the researcher and is destroyed once the course grade is out.
- There is no payment, and no real money moves in the app.

## 3. What is tested

| | |
|---|---|
| App | Android APK built from `main` at commit `c9b8a2c` (9 Dec 2026), with `API_BASE=https://api-handsman.devarkdev.uz` |
| APK SHA-256 (arm64-v8a) | `96a13ea9c20db725a953f4344e02d9f8e6744d321af84cf25dac9eee96f5e4db` |
| Backend | `api-handsman.devarkdev.uz`. Its Python files were checked against `c9b8a2c` on 9 Dec 2026 and are identical, apart from the test files. |
| Out of scope | Click/Payme top-up (merchant keys not configured), myID (stub, not shown in the app), push notifications on iOS, a worker rating the hirer (the API accepts it; the app has no screen for it) |

The APK was built with Flutter 3.50.1, from `mobile/`:

```bash
flutter build apk --release --split-per-abi --android-skip-build-dependency-validation \
  --dart-define=API_BASE=https://api-handsman.devarkdev.uz
```

`--android-skip-build-dependency-validation` is needed because the project pins Android Gradle
Plugin 9.0.1 and Flutter 3.50.1 asks for 9.1.1 or later. The Gradle wrapper was also raised
from 9.1.0 to 9.3.1 for this build only, and `flutter pub get` re-resolved `pubspec.lock`
(23 lines added, 15 removed). None of these three changes is committed, so the exact package versions in
the APK are not recorded in the repository.

## 4. Before the session (researcher)

1. **Email codes.** Registration sends a six-digit code by email. Make sure the server really sends
   email; on 9 Dec 2026 it was set to print codes to its log. Then register a throwaway account on
   your own phone and check that the code arrives.
2. **Dry run.** On your own phone, run the whole loop once with two accounts. Note anything that
   breaks, and fix it or work around it **before** the session, not during it.
3. **Clean feed.** Close or hide the existing posted jobs, so participants see only their own.
4. **Wallets.** When the three workers have registered, credit each worker's wallet with
   **100,000 so'm** in Django admin (`/admin/` → Wallets → manual top-up, provider MANUAL).
   This is a stand-in for Click/Payme. Record it in the results.
5. **Materials.** Print one consent form and one questionnaire per participant, and one role card
   each. Send the APK before the session; do not count the install time.

## 5. Tasks

Every task has a fixed **success criterion**. During a task, the researcher watches and does not
help. Help is given only if the participant asks for it or is stuck for three minutes; the task
is then scored **assisted**.

| # | Who | Task | Success when |
|---|---|---|---|
| T1 | all | Register with your role and confirm the email code | The app's home screen is shown |
| T2 | W | Set a daily rate of 150,000 so'm in Profile | The profile shows 150,000 |
| T3 | H | Post a job. H1: 2 days, 2 workers, category *Yuk tashish*. H2: 1 day, 1 worker, category *Tozalash* | The job is in *E'lonlarim* with the right days and number of workers |
| T4 | W | Find the hirer's job and apply. W1 and W2 apply to H1's job, W3 to H2's | The application appears under *Nomzodlar* |
| T5 | H | Send an offer (*Taklif qilish*) to each applicant | Each applicant shows *Taklif qilingan* |
| T6 | W | Find the offer and accept it (*Qabul qilish*) | The job shows as *Biriktirilgan* |
| T7 | all | Worker sends the hirer a chat message; hirer replies | Both messages are visible on both phones |
| T8 | H | Mark the job as started | The job shows *Jarayonda* |
| T9 | W | For every day: upload a photo and submit the day | Every day shows *Dalil yuklangan* |
| T10 | H | Confirm every day of every worker | The job is *Yakunlangan* |
| T11 | H | Rate every worker | No rating prompt is left |
| T12 | W | In *Hamyon*, find how much commission this job cost and say it aloud | W1 and W2 say 45,000; W3 says 22,500 (150,000 × days × 15 %) |
| T13 | H | Say how much you pay each worker, and whether that money goes through the app | H1: 300,000 per worker; H2: 150,000; and the wage is paid directly, not through the app |

T12 and T13 test whether participants understand the payment model: the commission comes from the
worker's wallet, and the wage never passes through the app. The paper's design depends on this.

## 6. Metrics (fixed before measurement)

1. **Task completion.** Every attempt is scored as *unaided success*, *assisted success* or
   *failed*. Report the three counts per task, and the **unaided completion rate**: unaided
   successes divided by attempts, over all tasks.
2. **Comprehension.** The number of correct answers to T12 (out of 3) and to T13 (out of 2).
3. **System Usability Scale (SUS)** (Brooke, 1996), given in Uzbek: ten items, each answered 1–5.
   - Score = 2.5 × [Σ(odd item − 1) + Σ(5 − even item)], from 0 to 100.
   - Report each participant's score, the median and the range.
   - With n = 5, do not report a mean with a confidence interval as if it generalised.
   - The Uzbek wording is the researcher's own translation and has not been validated; state that
     as a limitation.
4. **Usability problems.** Log every problem observed: the task, the participant, what happened,
   and a severity from 0 to 4 (Nielsen: 0 = not a problem, 4 = catastrophe). Report the list with
   duplicates merged and the number of participants who hit each problem.
5. **Session time.** Clock time from T1 to the last task, per participant. Report it only as
   context. Five people work in parallel and wait for each other, so it is not a time-on-task
   measure.

### SUS: worked examples (check any spreadsheet or script against these)

| Answers, items 1–10 | Odd part | Even part | Score |
|---|---|---|---|
| 3 3 3 3 3 3 3 3 3 3 | 5 × 2 = 10 | 5 × 2 = 10 | 2.5 × 20 = **50** |
| 5 1 5 1 5 1 5 1 5 1 | 5 × 4 = 20 | 5 × 4 = 20 | 2.5 × 40 = **100** |
| 4 2 4 1 5 2 4 2 4 3 | 3+3+4+3+3 = 16 | 3+4+3+3+2 = 15 | 2.5 × 31 = **77.5** |

## 7. Data handling

- **What is collected.**
  - In the app: name, phone number, email, a hashed password, job posts, chat messages, proof
    photos (EXIF stripped by the server) and ratings.
  - Outside the app: the researcher's observation notes and the questionnaires, both under
    P-numbers.
- **Where it is stored.** The app data is on the TerraJobs server, a VPS in France run by the
  researcher. Uzbek law (ZRU-547) expects citizens' personal data to be stored in Uzbekistan. The
  consent form tells participants where the server is. Participants are asked to enter as little
  as possible: a first name is enough; no real address; no photos of faces or documents. Report
  this as a limitation.
- **Outside git and AI tools.** Consent forms, observation notes and questionnaire answers never
  go into git or an AI assistant with names on them. Use P-numbers only. Raw files go in
  `docs/usability-test/data/`, which is ignored by git.
- **Deletion.** Participants' accounts and data are deleted from the server once the course is
  graded, and by **31 January 2027** at the latest. Any participant can withdraw at any time, and
  their data is then deleted.
- **Ethics.** Ask the instructor (Dr. Eugene Castro) whether the course needs ethics approval for
  a test with five people, **before** the session.

## 8. Observation sheet (one per participant)

```
P__   Role: H1 / H2 / W1 / W2 / W3   Date: ________   Start: ______   End: ______

Task  Unaided  Assisted  Failed   Notes (what happened, where they hesitated)
T1      [ ]      [ ]       [ ]    ____________________________________________
T2      [ ]      [ ]       [ ]    ____________________________________________
...     (W: T1, T2, T4, T6, T7, T9, T12 · H: T1, T3, T5, T7, T8, T10, T11, T13)
T12/T13 answer given: ___________________   correct [ ]

Problems seen (task · description · severity 0–4)
1. ____________________________________________________________
2. ____________________________________________________________
```
