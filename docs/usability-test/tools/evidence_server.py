# Runs inside the TerraJobs Django shell (piped in by tools/collect.sh, which first sets
# SINCE, SELECT and CONFEDERATE). Reads the server's records for each role and prints one line,
# "OUT:" + JSON, with role codes, task statuses, timestamps and counts only: no names, phone
# numbers, emails, message text or photos. Read-only: it changes nothing.
#
# Task rules: PROTOCOL.md section 9.1, item 4.
import json
import re
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.utils import timezone
from django.utils.dateparse import parse_datetime

from chat.models import Conversation, Message
from jobs.models import Job, JobApplication, JobAssignment, JobDay
from reviews.models import Review
from wallet.models import LedgerEntry, TopUp

U = get_user_model()
since = parse_datetime(SINCE)  # noqa: F821  (set by collect.sh)
CODE_RE = re.compile(r"\b([HW])\s*-?\s*([1-3])\b", re.I)
HIRER_OF = {"W1": "H1", "W2": "H1", "W3": "H2"}
CARD = {"H1": (2, 2), "H2": (1, 1)}                     # (days, workers) on the role card
STARTED = {"in_progress", "proof_uploaded", "completed"}


def iso(dt):
    return dt.isoformat() if dt else None


def code_of(u):
    if SELECT == "scenario":  # noqa: F821
        return u.first_name if u.last_name == "(avto)" else None
    m = CODE_RE.search(f"{u.first_name} {u.last_name}")
    return (m.group(1) + m.group(2)).upper() if m else None


def task(status, at=None, detail=""):
    return {"status": status, "at": iso(at), "detail": detail}


# ---- match accounts to roles ----
qs = U.objects.filter(created_at__gte=since, is_superuser=False).order_by("created_at")
qs = qs.filter(last_name="(avto)") if SELECT == "scenario" else qs.exclude(last_name="(avto)")  # noqa: F821
candidates, unmapped = {}, []
for u in qs:
    code = code_of(u)
    if not code:
        unmapped.append({"user_id": u.pk, "role": u.role, "reason": "no role code in the name"})
        continue
    want = "hirer" if code[0] == "H" else "worker"
    if u.role != want:
        unmapped.append({"user_id": u.pk, "role": u.role, "reason": f"name says {code} but registered as {u.role}"})
        continue
    candidates.setdefault(code, []).append(u)

people, extra = {}, []
for code, us in candidates.items():
    # Prefer a verified account; among those, the newest (a re-registration after a mistake).
    best = sorted(us, key=lambda u: (u.is_email_verified, u.created_at))[-1]
    people[code] = best
    extra += [{"user_id": u.pk, "role": u.role, "reason": f"another account named {code}"}
              for u in us if u is not best]


def job_of(hcode):
    u = people.get(hcode)
    if not u or not hasattr(u, "hirer_profile"):
        return None, 0
    jobs = list(Job.objects.filter(hirer=u.hirer_profile, created_at__gte=since))
    if not jobs:
        return None, 0
    best = max(jobs, key=lambda j: (j.assignments.count(), j.applications.count(), j.created_at))
    return best, len(jobs)


def chats(job, user):
    return Conversation.objects.filter(job=job, participants=user)


out = {"since": SINCE, "collected_at": iso(timezone.now()), "select": SELECT,  # noqa: F821
       "confederates": CONFEDERATE, "participants": {},  # noqa: F821
       "unmapped_accounts": unmapped, "extra_accounts": extra}

for code in ["H1", "H2", "W1", "W2", "W3"]:
    u = people.get(code)
    rec = {"present": u is not None, "first_at": None, "last_at": None, "tasks": {}, "context": {}}
    out["participants"][code] = rec
    T = rec["tasks"]
    if u is None:
        for t in (["T1", "T3", "T5", "T7", "T8", "T10", "T11"] if code[0] == "H" else ["T1", "T2", "T4", "T6", "T7", "T9"]):
            T[t] = task("not_done", detail="no account with this role code")
        continue
    stamps = [u.created_at]
    T["T1"] = task("done" if u.is_email_verified else "not_done", u.created_at,
                   "" if u.is_email_verified else "email code never confirmed")

    if code[0] == "W":
        wp = u.worker_profile
        T["T2"] = task("done" if wp.daily_rate == Decimal("150000") else "not_done",
                       detail=f"daily rate {wp.daily_rate:.0f}")
        job, _ = job_of(HIRER_OF[code])
        app = JobApplication.objects.filter(job=job, worker=wp).first() if job else None
        asg = JobAssignment.objects.filter(job=job, worker=wp).first() if job else None
        others = JobApplication.objects.filter(worker=wp, created_at__gte=since).exclude(job=job).count()
        if not job:
            T["T4"] = task("blocked", detail=f"{HIRER_OF[code]}'s job was never posted")
        elif app:
            T["T4"] = task("done", app.created_at, f"{others} application(s) to other jobs" if others else "")
            stamps.append(app.created_at)
        else:
            T["T4"] = task("not_done", detail=f"{others} application(s) to other jobs" if others else "")
        if asg and asg.attached_at:
            T["T6"] = task("done", asg.attached_at)
            stamps.append(asg.attached_at)
        elif app and app.status in ("offered", "declined"):
            T["T6"] = task("not_done", detail=f"offer {app.status}")
        else:
            T["T6"] = task("blocked", detail="no offer received")
        if not (asg and asg.attached_at):
            T["T7"] = task("blocked", detail="not attached to the job")
        else:
            msgs = Message.objects.filter(conversation__in=chats(job, u), sender=u).order_by("created_at")
            T["T7"] = task("done" if msgs.exists() else "not_done",
                           msgs.first().created_at if msgs.exists() else None, f"{msgs.count()} message(s) sent")
            stamps += [m.created_at for m in msgs]
        if not asg or (job.status not in STARTED and asg.status not in STARTED):
            T["T9"] = task("blocked", detail="job not started")
        else:
            days = list(asg.days.all())
            ok = [d for d in days if d.proof_uploaded_at and d.photos.exists()]
            T["T9"] = task("done" if days and len(ok) == len(days) else "not_done",
                           max((d.proof_uploaded_at for d in ok), default=None),
                           f"{len(ok)} of {len(days)} day(s) with proof")
            stamps += [d.proof_uploaded_at for d in ok]
        rec["context"] = {
            "daily_rate": f"{wp.daily_rate:.2f}",
            "credited": TopUp.objects.filter(wallet__user=u, provider=TopUp.Provider.MANUAL).exists(),
            "commission_total": f"{asg.commission_total:.2f}" if asg and asg.commission_total is not None else None,
            "commission_captured": f"{sum((e.amount for e in LedgerEntry.objects.filter(wallet__user=u, job=job, entry_type='capture')), Decimal(0)):.2f}" if job else None,
        }
    else:
        job, njobs = job_of(code)
        if not job:
            T["T3"] = task("not_done", detail="no job posted")
            for t in ("T5", "T7", "T8", "T10", "T11"):
                T[t] = task("blocked", detail="no job")
            rec["context"] = {"wages": {}}
        else:
            days_want, workers_want = CARD[code]
            right = job.days == days_want and job.workers_needed == workers_want
            T["T3"] = task("done" if right else "not_done", job.created_at,
                           f"{job.days} day(s), {job.workers_needed} worker(s), category {job.category.name}; {njobs} job(s) posted")
            stamps.append(job.created_at)
            mine = [w for w, h in HIRER_OF.items() if h == code and w in people]
            wps = {w: people[w].worker_profile for w in mine}
            apps = {w: JobApplication.objects.filter(job=job, worker=wp).first() for w, wp in wps.items()}
            applied = {w: a for w, a in apps.items() if a}
            if not applied:
                T["T5"] = task("blocked", detail="no participant applied")
            else:
                offered = [w for w, a in applied.items()
                           if a.status in ("offered", "accepted", "declined")
                           or JobAssignment.objects.filter(job=job, worker=wps[w]).exists()]
                T["T5"] = task("done" if len(offered) == len(applied) else "not_done",
                               detail=f"{len(offered)} of {len(applied)} applicant(s) offered")
            wrote, replied = 0, []
            for w in mine:
                for c in chats(job, people[w]).filter(participants=u):
                    if c.messages.filter(sender=people[w]).exists():
                        wrote += 1
                        r = c.messages.filter(sender=u).order_by("created_at").first()
                        if r:
                            replied.append(r.created_at)
                        stamps += [m.created_at for m in c.messages.filter(sender=u)]
            T["T7"] = (task("blocked", detail="no worker wrote") if not wrote else
                       task("done" if len(replied) == wrote else "not_done", max(replied, default=None),
                            f"replied in {len(replied)} of {wrote} chat(s)"))
            asgs = list(job.assignments.filter(attached_at__isnull=False))
            T["T8"] = (task("blocked", detail="no worker attached") if not asgs else
                       task("done" if job.status in STARTED or any(a.status in STARTED for a in asgs) else "not_done",
                            detail=f"job status {job.status}"))
            proofed = [d for d in JobDay.objects.filter(job=job) if d.proof_uploaded_at]
            confirmed = [d for d in proofed if d.confirmed_at]
            T["T10"] = (task("blocked", detail="no proof uploaded") if not proofed else
                        task("done" if len(confirmed) == len(proofed) else "not_done",
                             max((d.confirmed_at for d in confirmed), default=None),
                             f"{len(confirmed)} of {len(proofed)} day(s) with proof confirmed; job {job.status}"))
            stamps += [d.confirmed_at for d in confirmed]
            done_asgs = [a for a in asgs if a.status == "completed"]
            rated = [Review.objects.filter(job=job, author=u, subject=a.worker.user).first() for a in done_asgs]
            T["T11"] = (task("blocked", detail="no assignment completed") if not done_asgs else
                        task("done" if all(rated) else "not_done",
                             max((r.created_at for r in rated if r), default=None),
                             f"{sum(1 for r in rated if r)} of {len(done_asgs)} worker(s) rated"))
            stamps += [r.created_at for r in rated if r]
            code_by_wp = {wp.pk: w for w, wp in wps.items()}
            rec["context"] = {"wages": {code_by_wp.get(a.worker_id, f"other-{a.worker_id}"):
                                        f"{a.daily_rate_locked * job.days:.2f}" for a in asgs if a.daily_rate_locked is not None}}
    stamps = [s for s in stamps if s]
    rec["first_at"], rec["last_at"] = iso(min(stamps)), iso(max(stamps))

print("OUT:" + json.dumps(out))
