# TerraJobs usability test (n = 5): protocol

Written on 9 December 2026, **before any session has run**. The tasks and metrics below are fixed
here. If anything changes after the first session, report both the original and the changed
version, and say why it changed.

Participant materials, in Uzbek (consent, guide, role cards, questionnaire):
[`participant-pack.uz.html`](participant-pack.uz.html).

> **Amendment 1 (9 December 2026, before any session):** the session runs remotely over Telegram,
> with task completion read from the server's records instead of an observer. Section 9 lists
> every change. Sections 1–8 are kept as first written, so both versions can be reported.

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

## 9. Amendment 1: remote session (9 December 2026, before any session)

**Why.** The test has to run before the final presentation, and the five people are not available
in one place. So the session runs remotely: each participant uses their own phone, and the group
coordinates in a Telegram chat. The researcher cannot see the screens, so section 5's
observation is replaced by the server's own records. Everything below was fixed before any
session ran.

### 9.1 What changes

1. **The researcher as a confederate.** If only four participants are available, the researcher
   plays **H2** as a *confederate*: his account lets W3 do their tasks, but his own tasks are not
   scored and he does not answer the questionnaire. The scored sample is then **n = 4** (H1, W1,
   W2, W3). The report states whether H2 was a participant or the researcher.
2. **Consent.** Consent is given verbally to the researcher before the session; there is no signed
   form. The Telegram message sent before the session tells participants what is collected, where it is stored,
   when it is deleted and that they can stop at any time
   ([`remote/messages.uz.md`](remote/messages.uz.md), message 1). The researcher writes the date
   each person agreed on his private name list.
3. **No names in the app.** Participants type their **role code** (H1, W2, …) in the app's
   *To'liq ism* field instead of their name. The database then holds no participant names. The
   evidence script uses the code to match accounts to roles.
4. **Task completion (T1–T11) comes from server records.** After the session the researcher runs
   `tools/collect.sh evidence`. It reads the records below and writes
   `data/evidence.json`. That file holds role codes, statuses, timestamps and counts only: no phone
   numbers, emails, message text or photos.

   | Task | Section 5 success criterion | Server record that counts as done | *Blocked* when |
   |---|---|---|---|
   | T1 | Home screen shown | An account with the role code and the right role, email verified | — |
   | T2 | Profile shows 150,000 | Worker's daily rate is 150,000 | — |
   | T3 | Job in *E'lonlarim*, right days and workers | A job by the hirer with the days and workers on the role card | — |
   | T4 | Application under *Nomzodlar* | The worker's application on the right hirer's job | That job was never posted |
   | T5 | Each applicant *Taklif qilingan* | Every participant who applied reached *offered* or later | Nobody applied |
   | T6 | Job *Biriktirilgan* | The worker is attached to the job | The worker got no offer |
   | T7 (W) | Message visible | At least one message from the worker in the job's chat | Worker not attached |
   | T7 (H) | Reply visible | At least one hirer message in every chat where a worker wrote | No worker wrote |
   | T8 | *Jarayonda* | Job status *in progress* or later | No worker attached |
   | T9 | Every day *Dalil yuklangan* | Every day of the worker's assignment has proof with at least one photo | Job not started |
   | T10 | Job *Yakunlangan* | Every day that has proof is confirmed | No proof uploaded |
   | T11 | No rating prompt left | A rating for every worker whose assignment completed | No assignment completed |

   T10 changes: section 5 asked for the job to reach *Yakunlangan*. That needs every worker's proof,
   so a hirer would fail T10 because of a worker. Here the hirer is scored only on the days they
   could confirm.
5. **Unaided, assisted, failed, blocked.**
   - *Failed*: no server record by the time evidence is collected.
   - *Assisted*: done, and either the researcher's help log has an entry for that participant and task,
     or the participant names the task in the questionnaire's *Yordam* line. Help from another
     participant counts too.
   - *Unaided*: done, with neither.
   - *Blocked* (new): the task could not be tried because another participant's step never
     happened. Blocked tasks are reported but not counted as attempts. To avoid blocking, the
     researcher helps a participant who has been stuck for three minutes; that task is then
     *assisted*.
   - **Unaided completion rate** = unaided ÷ (attempts − blocked), over T1–T11.
6. **Help log.** The researcher answers questions only in private Telegram messages and writes
   each one in `data/help-log.txt`: time, role code, task, what was asked and what he said.
7. **T12 and T13 move to the questionnaire** and count only towards comprehension (metric 2), not
   task completion. The correct answer is what the server recorded for that participant, not the
   role card's number: T12 is the commission actually captured from that worker; T13 is the wage
   agreed (locked daily rate × days) for each worker, with "not through the app". A participant who
   set a different daily rate is therefore not marked wrong for doing the arithmetic on their own
   rate.
8. **Questionnaire.** The same SUS items and open questions are sent as a private Telegram message
   (message 4). Replies are pasted into `data/answers.txt` under the role code, without names.
9. **Usability problems.** These are taken from the help log, the questionnaire's *B* answers, and every
   failed or assisted task. The researcher gives each a severity (0–4) after the session. This
   finds fewer problems than watching would: a participant who worked something out alone and did
   not mention it leaves no trace. Report that as a limitation.
10. **Session time.** Per participant, from account creation to their last recorded action. Context
    only, as before.
11. **Data handling.** `data/evidence.json`, `data/help-log.txt` and `data/answers.txt` hold role
    codes only and stay in `data/` (ignored by git). Because they carry no names, they may be
    analysed with an AI assistant, as section 7 allows. The aggregated results report is committed.

### 9.2 What does not change

The task list and its order, the roles, the SUS items and scoring (section 6, worked examples
included), the severity scale, the server and APK (section 3), the deletion date (31 January
2027) and the ethics question to Dr. Castro (section 7) all stay as they are.

### 9.3 Running it

Session-day steps and every message are in [`remote/messages.uz.md`](remote/messages.uz.md).
The commands, run from `docs/usability-test/`:

```bash
tools/collect.sh credit "2026-12-10 15:00"          # after the workers register: 100,000 so'm each
tools/collect.sh evidence "2026-12-10 15:00" H2     # after the session; H2 = confederate, or omit
python3 tools/analyse.py                            # writes data/results.md from the three data files
```

The time is the session start in Tashkent time. Only accounts created after it are read.
`python3 -m unittest discover -s tools` runs the scoring tests. They include the SUS worked
examples from section 6.

**Role cards.** The Telegram role cards (message 2) are the participant pack's cards with three
changes: the *To'liq ism* field takes the role code, participants post a short note in the group
after each step, and T12/T13 move to the questionnaire.

**Checked before use (9 December 2026).** `tools/collect.sh evidence-scenario` read the five
accounts of the automated run ([`e2e-run-2026-12-09.md`](e2e-run-2026-12-09.md)): all 32
tasks came back *done*. The commissions came back as 45,000, 45,000 and 22,500 so'm, and the wages
as 300,000 per worker for H1 and 150,000 for H2. All of these match that run. The credit script, run as a dry run on
the same accounts, found all three workers already credited and changed nothing.
