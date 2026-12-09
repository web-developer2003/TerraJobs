"""End-to-end run of the usability-test scenario (PROTOCOL.md, section 5) against the live API.

Five role-coded accounts (H1, H2, W1, W2, W3) go through the whole job loop over HTTPS, the
same path the app uses. Two steps need the server operator and are done over SSH, as the protocol
says the researcher does them: reading the emailed code (the server's email backend prints codes
instead of sending them) and crediting worker wallets (Django admin's manual top-up path).

Every check compares an expected value with what the API returned. Nothing is invented: the
report contains only what this run observed.

Usage: python3 e2e_scenario.py REPORT.md
"""
import io
import json
import secrets
import subprocess
import sys
import time
from datetime import datetime, timezone
from decimal import Decimal

import requests
from PIL import Image

API = "https://api-handsman.devarkdev.uz/api"
SSH = ["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=20", "root@167.86.97.195",
       "docker exec -i handsman-web python manage.py shell"]
RATE = Decimal("150000")
CREDIT = Decimal("100000")
COMMISSION = Decimal("0.15")

results = []          # (task, check, expected, actual, ok)
created_user_ids = []


def check(task, what, expected, actual):
    ok = expected == actual
    results.append((task, what, str(expected), str(actual), ok))
    print(("PASS " if ok else "FAIL ") + f"{task}: {what} | expected {expected} | got {actual}")
    return ok


def server(code):
    """Run Python in the Django shell on the server; the code prints one JSON line prefixed OUT:."""
    p = subprocess.run(SSH, input=code, capture_output=True, text=True, timeout=120)
    for line in p.stdout.splitlines():
        if line.startswith("OUT:"):
            return json.loads(line[4:])
    raise RuntimeError(f"server step failed: {p.stdout[-400:]} {p.stderr[-400:]}")


class Account:
    def __init__(self, code, role):
        self.code, self.role = code, role
        self.phone = "+99890" + "".join(secrets.choice("0123456789") for _ in range(7))
        self.email = f"avto.{code.lower()}.{secrets.token_hex(3)}@example.com"
        self.password = secrets.token_urlsafe(14)   # never printed or stored
        self.token = None
        self.user = None

    def h(self):
        return {"Authorization": f"Bearer {self.token}"}

    def get(self, path, **kw):
        return requests.get(API + path, headers=self.h(), timeout=30, **kw)

    def post(self, path, **kw):
        return requests.post(API + path, headers=self.h(), timeout=30, **kw)

    def patch(self, path, **kw):
        return requests.patch(API + path, headers=self.h(), timeout=30, **kw)


def register(acc):
    r = requests.post(API + "/auth/register/", json={
        "phone": acc.phone, "email": acc.email, "password": acc.password, "role": acc.role,
        "first_name": acc.code, "last_name": "(avto)",
    }, timeout=30)
    check("T1", f"{acc.code} register → HTTP", 201, r.status_code)
    code = server(
        "from accounts.models import EmailVerification as E, User\n"
        f"u=User.objects.get(phone='{acc.phone}')\n"
        "import json; print('OUT:'+json.dumps({'id': u.pk, 'active': u.is_active, "
        "'code': E.objects.get(user=u).code}))\n")
    created_user_ids.append(code["id"])
    check("T1", f"{acc.code} inactive until code entered", False, code["active"])
    wrong = requests.post(API + "/auth/verify-email/", json={"phone": acc.phone, "code": "000000" if code["code"] != "000000" else "111111"}, timeout=30)
    check("T1", f"{acc.code} wrong code refused → HTTP", 400, wrong.status_code)
    r = requests.post(API + "/auth/verify-email/", json={"phone": acc.phone, "code": code["code"]}, timeout=30)
    check("T1", f"{acc.code} right code → HTTP", 200, r.status_code)
    body = r.json()
    acc.token, acc.user = body["access"], body["user"]
    check("T1", f"{acc.code} role", acc.role, acc.user.get("role"))


def credit(acc):
    out = server(
        "from django.utils import timezone\n"
        "from accounts.models import User\n"
        "from wallet.models import TopUp\n"
        "from wallet import services as ws\n"
        f"u=User.objects.get(phone='{acc.phone}'); w=u.wallet\n"
        f"t=TopUp.objects.create(wallet=w, amount={CREDIT}, provider=TopUp.Provider.MANUAL, "
        "status=TopUp.Status.PAID, paid_at=timezone.now())\n"
        f"ws.top_up(w, {CREDIT}, reference=f'manual-topup-{{t.pk}}', "
        "note='Researcher credit for the usability scenario (not real money)', "
        "created_by=User.objects.get(pk=1))\n"
        "import json; print('OUT:'+json.dumps({'ok': True}))\n")
    w = acc.get("/wallet/").json()
    check("prep", f"{acc.code} wallet after researcher credit", CREDIT, Decimal(str(w["available"])))
    return out


def wallet(acc):
    w = acc.get("/wallet/").json()
    return Decimal(str(w["available"])), Decimal(str(w["reserved"]))


def proof_image(label):
    im = Image.new("RGB", (640, 480), (90, 120, 160))
    buf = io.BytesIO()
    im.save(buf, "JPEG", quality=80)
    buf.seek(0)
    return (f"{label}.jpg", buf, "image/jpeg")


def main(report_path):
    started = datetime.now(timezone.utc)
    H1, H2 = Account("H1", "hirer"), Account("H2", "hirer")
    W1, W2, W3 = Account("W1", "worker"), Account("W2", "worker"), Account("W3", "worker")
    everyone = [H1, H2, W1, W2, W3]

    for a in everyone:
        register(a)
    for w in (W1, W2, W3):
        credit(w)

    # T2 daily rate
    for w in (W1, W2, W3):
        r = w.patch("/me/worker-profile/", json={"daily_rate": str(RATE)})
        check("T2", f"{w.code} set daily rate → HTTP", 200, r.status_code)
        check("T2", f"{w.code} daily rate saved", RATE, Decimal(str(r.json().get("daily_rate"))))

    # T3 post jobs
    cats = {c["name"]: c["id"] for c in requests.get(API + "/categories/", timeout=30).json()}
    jobs = {}
    for hirer, title, cat, days, n in ((H1, "Kvartira ko'chirish — 2 kishi kerak", "Moving", 2, 2),
                                       (H2, "Hovlini tozalash", "Cleaning", 1, 1)):
        r = hirer.post("/jobs/", json={"title": title, "description": "Avtomatik ssenariy",
                                       "category_id": cats[cat], "city": "Toshkent",
                                       "district": "Yunusobod", "address": "Sinov manzili",
                                       "days": days, "workers_needed": n})
        check("T3", f"{hirer.code} post job → HTTP", 201, r.status_code)
        jobs[hirer.code] = r.json()["id"]
        d = hirer.get(f"/jobs/{jobs[hirer.code]}/").json()
        check("T3", f"{hirer.code} job status / days / workers", ("posted", days, n),
              (d["status"], d["days"], d["workers_needed"]))

    # T4 apply
    feed = W1.get("/jobs/").json()
    feed = feed.get("results", feed) if isinstance(feed, dict) else feed
    feed_ids = {j["id"] for j in feed}
    check("T4", "both jobs visible in the worker feed", True, {jobs["H1"], jobs["H2"]} <= feed_ids)
    for w, h in ((W1, "H1"), (W2, "H1"), (W3, "H2")):
        r = w.post(f"/jobs/{jobs[h]}/apply/", json={"message": "Salom"})
        check("T4", f"{w.code} apply → HTTP 2xx", True, r.status_code in (200, 201))

    # T5 offer
    for hirer, workers in ((H1, (W1, W2)), (H2, (W3,))):
        apps = hirer.get(f"/jobs/{jobs[hirer.code]}/applications/").json()
        apps = apps.get("results", apps) if isinstance(apps, dict) else apps
        check("T5", f"{hirer.code} sees applicants", len(workers), len(apps))
        for a in apps:
            r = hirer.post(f"/jobs/{jobs[hirer.code]}/offer/", json={"worker_id": a["worker"]["id"]})
            check("T5", f"{hirer.code} offer to applicant → HTTP 2xx", True, r.status_code in (200, 201))
    notes = W1.get("/notifications/").json()
    notes = notes.get("results", notes) if isinstance(notes, dict) else notes
    check("T5", "W1 got an in-app notification about the offer", True, len(notes) > 0)

    # T6 accept
    for w, h, days in ((W1, "H1", 2), (W2, "H1", 2), (W3, "H2", 1)):
        r = w.post(f"/jobs/{jobs[h]}/accept-offer/", json={})
        check("T6", f"{w.code} accept offer → HTTP", 200, r.status_code)
        reserve = RATE * days * COMMISSION
        check("T6", f"{w.code} wallet (available, reserved) after accept",
              (CREDIT - reserve, reserve), wallet(w))
    for hirer in (H1, H2):
        check("T6", f"{hirer.code} job status after all slots filled", "attached",
              hirer.get(f"/jobs/{jobs[hirer.code]}/").json()["status"])

    # T7 chat
    for w, hirer in ((W1, H1), (W2, H1), (W3, H2)):
        conv = w.get(f"/jobs/{jobs[hirer.code]}/conversation/").json()
        r = w.post(f"/conversations/{conv['id']}/messages/", json={"text": "Salom, ertaga soat 9 da boraman."})
        check("T7", f"{w.code} sends message → HTTP", 201, r.status_code)
        hconv = hirer.get(f"/jobs/{jobs[hirer.code]}/conversation/",
                          params={"with": w.user["id"]}).json()
        check("T7", f"{hirer.code} opens the same conversation as {w.code}", conv["id"], hconv["id"])
        r = hirer.post(f"/conversations/{hconv['id']}/messages/", json={"text": "Yaxshi, kutaman."})
        check("T7", f"{hirer.code} replies → HTTP", 201, r.status_code)
        msgs = w.get(f"/conversations/{conv['id']}/messages/").json()
        msgs = msgs.get("results", msgs) if isinstance(msgs, dict) else msgs
        check("T7", f"{w.code} sees both messages", 2, len(msgs))

    # T8 start
    for hirer in (H1, H2):
        r = hirer.post(f"/jobs/{jobs[hirer.code]}/start/", json={})
        check("T8", f"{hirer.code} start → HTTP", 200, r.status_code)
        check("T8", f"{hirer.code} job status", "in_progress", hirer.get(f"/jobs/{jobs[hirer.code]}/").json()["status"])

    # T9 proof per day, T10 confirm per day
    for w, hirer in ((W1, H1), (W2, H1), (W3, H2)):
        detail = w.get(f"/jobs/{jobs[hirer.code]}/").json()
        mine = [a["id"] for a in detail["assignments"] if a["worker"] and a["worker"].get("user_id") == w.user["id"]]
        days = [d for d in detail["work_days"] if d["assignment"] in mine]
        for d in sorted(days, key=lambda x: x["day_index"]):
            r = w.post(f"/job-days/{d['id']}/upload-proof/",
                       files={"images": proof_image(f"{w.code}-day{d['day_index']}")})
            check("T9", f"{w.code} day {d['day_index']} upload proof → status",
                  (200, "proof_uploaded"), (r.status_code, r.json().get("status")))
            r = hirer.post(f"/job-days/{d['id']}/confirm/", json={})
            check("T10", f"{hirer.code} confirms {w.code} day {d['day_index']} → status",
                  (200, "confirmed"), (r.status_code, r.json().get("status")))
    for hirer in (H1, H2):
        check("T10", f"{hirer.code} job status after every day confirmed", "completed",
              hirer.get(f"/jobs/{jobs[hirer.code]}/").json()["status"])

    # T11 rating
    for hirer, workers in ((H1, (W1, W2)), (H2, (W3,))):
        for w, stars in zip(workers, (5, 4)):
            r = hirer.post("/reviews/", json={"job": jobs[hirer.code], "subject": w.user["id"],
                                              "rating": stars, "comment": "Yaxshi ishladi"})
            check("T11", f"{hirer.code} rates {w.code} → HTTP", 201, r.status_code)
        again = hirer.post("/reviews/", json={"job": jobs[hirer.code], "subject": workers[0].user["id"],
                                              "rating": 1, "comment": "ikkinchi marta"})
        check("T11", f"{hirer.code} second rating of the same worker refused", True, again.status_code >= 400)

    # T12 commission + wage never touches the ledger
    for w, days in ((W1, 2), (W2, 2), (W3, 1)):
        fee = RATE * days * COMMISSION
        check("T12", f"{w.code} wallet (available, reserved) after completion", (CREDIT - fee, Decimal(0)), wallet(w))
        led = w.get("/wallet/ledger/").json()
        led = led.get("results", led) if isinstance(led, dict) else led
        kinds = sorted((e["entry_type"], abs(Decimal(str(e["amount"])))) for e in led)
        expected = sorted([("topup", CREDIT), ("reserve", fee)] + [("capture", RATE * COMMISSION)] * days)
        check("T12", f"{w.code} ledger entries", expected, kinds)
        check("T13", f"{w.code} no ledger entry equals a wage ({RATE * days})", False,
              any(a == RATE * days for _, a in kinds))

    finished = datetime.now(timezone.utc)
    write_report(report_path, started, finished, everyone, jobs)


def write_report(path, started, finished, everyone, jobs):
    passed = sum(1 for r in results if r[4])
    lines = [
        "# TerraJobs end-to-end scenario run",
        "",
        f"- Run: {started:%Y-%m-%d %H:%M:%S} – {finished:%H:%M:%S} UTC, against `{API}`",
        "- What it is: an automated functional check of the usability-test scenario (PROTOCOL.md §5) "
        "through the public HTTPS API, with five role-coded accounts. It is **not** a usability test: "
        "no person used the app, so there are no SUS scores, task times or usability findings here.",
        "- Accounts (user ids): " + ", ".join(a.code + "=" + str(a.user["id"]) for a in everyone) + "; "
        f"jobs: H1={jobs.get('H1')}, H2={jobs.get('H2')}",
        "- Done by the operator over SSH, as in the protocol: reading the email code from the database "
        "(the server prints codes instead of emailing them) and the 100,000 so'm manual wallet credit.",
        "",
        f"**Result: {passed} of {len(results)} checks passed.**",
        "",
        "| Task | Check | Expected | Got | |",
        "|---|---|---|---|---|",
    ]
    for t, w, e, a, ok in results:
        lines.append(f"| {t} | {w} | {e} | {a} | {'pass' if ok else '**FAIL**'} |")
    open(path, "w", encoding="utf-8").write("\n".join(lines) + "\n")
    json.dump({"user_ids": created_user_ids, "jobs": jobs}, open(path + ".ids.json", "w"))
    print(f"\n{passed}/{len(results)} checks passed → {path}")


if __name__ == "__main__":
    try:
        main(sys.argv[1])
    finally:
        json.dump({"user_ids": created_user_ids}, open(sys.argv[1] + ".created.json", "w"))
