"""Score the remote usability session (PROTOCOL.md sections 6 and 9) and write data/results.md.

Inputs, all under docs/usability-test/data/ (ignored by git, role codes only):
  evidence.json  written by `tools/collect.sh evidence` from the server's records
  answers.txt    the questionnaire replies, pasted under "Rol: W1" etc.
  help-log.txt   one line per help given: "15:42 W1 T4 what was asked / said"

Nothing here invents a value: a task, a SUS score or an answer that is missing stays missing,
and the report says so.

Usage, from docs/usability-test/:  python3 tools/analyse.py
"""
import json
import re
import sys
from datetime import datetime
from decimal import Decimal
from pathlib import Path

ROLES = ["H1", "H2", "W1", "W2", "W3"]
TASKS = {"H": ["T1", "T3", "T5", "T7", "T8", "T10", "T11"],
         "W": ["T1", "T2", "T4", "T6", "T7", "T9"]}
TASK_NAMES = {
    "T1": "Register and confirm email code", "T2": "Set daily rate 150,000",
    "T3": "Post the job", "T4": "Find the job and apply", "T5": "Send offers",
    "T6": "Accept the offer", "T7": "Chat (worker writes, hirer replies)", "T8": "Start the job",
    "T9": "Upload proof for every day", "T10": "Confirm every day", "T11": "Rate every worker",
}
OUTCOMES = ("unaided", "assisted", "failed", "blocked")


# ---------- SUS (section 6) ----------

def sus_score(answers):
    if len(answers) != 10 or any(not isinstance(x, int) or x < 1 or x > 5 for x in answers):
        raise ValueError(f"SUS needs ten answers from 1 to 5, got {answers}")
    odd = sum(answers[i] - 1 for i in range(0, 10, 2))
    even = sum(5 - answers[i] for i in range(1, 10, 2))
    return 2.5 * (odd + even)


def median(xs):
    s = sorted(xs)
    n = len(s)
    if n == 0:
        raise ValueError("median of nothing")
    return float(s[n // 2]) if n % 2 else (s[n // 2 - 1] + s[n // 2]) / 2


# ---------- parsing ----------

_APOS = str.maketrans({"‘": "'", "’": "'", "ʻ": "'", "ʼ": "'", "`": "'"})
_CODE = re.compile(r"\b[HWThw]\s?\d{1,2}\b")
_NUM = re.compile(r"(\d{1,3}(?:[ .,]\d{3})+|\d+(?:[.,]\d+)?)(\s*ming)?", re.I)


def parse_amounts(text):
    """Money amounts in so'm. '45 000', '45,000', '45 ming' and '22,5 ming' all count.
    Bare numbers under 1,000 (days, counts) are not amounts."""
    text = _CODE.sub(" ", (text or "").translate(_APOS))
    out = []
    for num, ming in _NUM.findall(text):
        if re.fullmatch(r"\d{1,3}(?:[ .,]\d{3})+", num):
            value = Decimal(re.sub(r"[ .,]", "", num))
        else:
            value = Decimal(num.replace(",", "."))
        if ming:
            value *= 1000
        if value >= 1000:
            out.append(int(value))
    return out


def _sus_values(role, value):
    nums = [int(x) for x in re.findall(r"\d+", value)]
    if len(nums) == 20 and nums[0::2] == list(range(1, 11)):
        nums = nums[1::2]                       # "1-4, 2-2, ..." numbered form
    try:
        sus_score(nums)
    except ValueError as e:
        raise ValueError(f"{role}: {e}") from None
    return nums


def parse_answers(text):
    text = (text or "").translate(_APOS)
    blocks, current, key = {}, None, None
    for line in text.splitlines():
        m = re.match(r"\s*rol\s*:\s*([hw][1-3])\b", line, re.I)
        if m:
            code = m.group(1).upper()
            current = blocks[code] = {"lines": {}}
            key = None
            continue
        if current is None or not line.strip():
            continue
        m = re.match(r"\s*(sus|yordam|komissiya|ish haqi|ilova orqali|[abc])\s*:\s*(.*)$", line, re.I)
        if m:
            key = m.group(1).lower()
            current["lines"][key] = m.group(2).strip()
        elif key:
            current["lines"][key] += " " + line.strip()
    out = {}
    for code, b in blocks.items():
        f = b["lines"]
        help_text = f.get("yordam", "")
        through = f.get("ilova orqali")
        if through is None:
            through_app = None
        elif re.search(r"\byo'?q\b|\byoq\b", through, re.I):
            through_app = False
        elif re.search(r"\bha\b", through, re.I):
            through_app = True
        else:
            through_app = None
        out[code] = {
            "sus": _sus_values(code, f["sus"]) if f.get("sus") else None,
            "help": {f"T{n}" for n in re.findall(r"[tT]\s*(\d{1,2})", help_text)},
            "commission": parse_amounts(f["komissiya"]) if "komissiya" in f else None,
            "wage": parse_amounts(f["ish haqi"]) if "ish haqi" in f else None,
            "through_app": through_app,
            "A": f.get("a"), "B": f.get("b"), "C": f.get("c"),
        }
    return out


def parse_help_log(text):
    entries = []
    for n, line in enumerate((text or "").splitlines(), 1):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        m = re.match(r"\s*(\d{1,2}:\d{2})\s+([HhWw][1-3])\s+([Tt]\d{1,2})\b\s*(.*)$", line)
        if not m:
            raise ValueError(f"help-log line {n} is not 'HH:MM ROLE TASK note': {line!r}")
        entries.append({"time": m.group(1), "role": m.group(2).upper(),
                        "task": m.group(3).upper(), "note": m.group(4).strip()})
    return entries


# ---------- scoring (section 9.1) ----------

def score(status, logged_help, self_help):
    if status == "blocked":
        return "blocked"
    if status != "done":
        return "failed"
    return "assisted" if (logged_help or self_help) else "unaided"


def t12_correct(amounts, commission_total):
    if commission_total is None:
        return None
    return int(Decimal(commission_total)) in (amounts or [])


def t13_correct(amounts, through_app, wages):
    if not wages:
        return None
    expected = {int(Decimal(w)) for w in wages}
    return through_app is False and set(amounts or []) == expected


def _minutes(first, last):
    if not first or not last:
        return None
    return round((datetime.fromisoformat(last) - datetime.fromisoformat(first)).total_seconds() / 60, 1)


def tally(evidence, answers, help_log):
    people = evidence["participants"]
    conf = set(evidence.get("confederates") or [])
    absent = [r for r in ROLES if r not in conf and not people[r]["present"]]
    scored = [r for r in ROLES if r not in conf and people[r]["present"]]
    logged = {(e["role"], e["task"]) for e in help_log}

    per_participant, per_task, outcome_of = {}, {}, {}
    for r in scored:
        counts = dict.fromkeys(OUTCOMES, 0)
        self_help = answers.get(r, {}).get("help", set())
        for t in TASKS[r[0]]:
            o = score(people[r]["tasks"][t]["status"], (r, t) in logged, t in self_help)
            counts[o] += 1
            per_task.setdefault((r[0], t), dict.fromkeys(OUTCOMES, 0))[o] += 1
            outcome_of[(r, t)] = o
        per_participant[r] = counts

    unaided = sum(c["unaided"] for c in per_participant.values())
    attempts = sum(c["unaided"] + c["assisted"] + c["failed"] for c in per_participant.values())
    all_unaided = [r for r in scored if per_participant[r]["unaided"] == len(TASKS[r[0]])]

    sus = {r: sus_score(answers[r]["sus"]) for r in scored if answers.get(r, {}).get("sus")}
    t12 = {r: (t12_correct(answers[r]["commission"], people[r]["context"].get("commission_total"))
               if r in answers else None)
           for r in scored if r[0] == "W"}
    t13 = {r: (t13_correct(answers[r]["wage"], answers[r]["through_app"],
                           list((people[r]["context"].get("wages") or {}).values()))
               if r in answers else None)
           for r in scored if r[0] == "H"}
    minutes = {r: m for r in scored
               if (m := _minutes(people[r].get("first_at"), people[r].get("last_at"))) is not None}

    return {"scored": scored, "absent": absent, "confederates": sorted(conf),
            "per_participant": per_participant, "per_task": per_task, "outcome_of": outcome_of,
            "unaided": unaided, "attempts": attempts, "all_unaided": all_unaided,
            "sus": sus, "t12": t12, "t13": t13, "minutes": minutes,
            "help_log": [e for e in help_log if e["role"] in scored],
            "open_answers": {r: {k: answers[r][k] for k in "ABC"} for r in scored if r in answers}}


# ---------- report ----------

def _pct(k, n):
    return f"{100 * k / n:.0f} %" if n else "n/a"


def _fmt(x):
    return f"{x:g}"


def _yes_no(v):
    return {True: "correct", False: "wrong", None: "not scorable"}[v]


def render(t, evidence):
    people = evidence["participants"]
    n = len(t["scored"])
    conf = t["confederates"]
    L = ["# TerraJobs usability test: results", ""]
    L.append(f"- Session: accounts created after {evidence['since']}; server records collected "
             f"{evidence['collected_at']}.")
    L.append(f"- Scored participants: **n = {n}** ({', '.join(t['scored']) or 'none'}).")
    if conf:
        L.append(f"- {', '.join(conf)} played by the researcher as a confederate: not scored, no questionnaire.")
    if t["absent"]:
        L.append(f"- No account found for {', '.join(t['absent'])}. The researcher must state whether "
                 "they did not take part or could not register (help log).")
    for key, label in (("unmapped_accounts", "Accounts that could not be matched to a role"),
                       ("extra_accounts", "Extra accounts with a role code (not scored)")):
        if evidence.get(key):
            L.append(f"- {label}: " + "; ".join(
                f"#{x['user_id']} ({x['role']}): {x['reason']}" for x in evidence[key]))
    L += ["- Method: remote session, task completion from server records, help from the researcher's "
          "log and the questionnaire (PROTOCOL.md, Amendment 1).", ""]

    L += ["## Task completion, T1–T11", "",
          "| Task | Who | Unaided | Assisted | Failed | Blocked |", "|---|---|---|---|---|---|"]
    for side in ("H", "W"):
        for task in TASKS[side]:
            c = t["per_task"].get((side, task))
            if c:
                who = "hirers" if side == "H" else "workers"
                L.append(f"| {task} {TASK_NAMES[task]} | {who} | {c['unaided']} | {c['assisted']} | "
                         f"{c['failed']} | {c['blocked']} |")
    L += ["", f"**Unaided completion rate: {t['unaided']} of {t['attempts']} attempts "
              f"({_pct(t['unaided'], t['attempts'])}).** Blocked tasks are not attempts.",
          f"Participants who completed every task unaided: **{len(t['all_unaided'])} of {n}**"
          + (f" ({', '.join(t['all_unaided'])})." if t["all_unaided"] else "."), ""]

    L += ["## Per participant", "",
          "| Role | Unaided | Assisted | Failed | Blocked | SUS | Minutes |", "|---|---|---|---|---|---|---|"]
    for r in t["scored"]:
        c = t["per_participant"][r]
        L.append(f"| {r} | {c['unaided']} | {c['assisted']} | {c['failed']} | {c['blocked']} | "
                 f"{_fmt(t['sus'][r]) if r in t['sus'] else 'no answer'} | "
                 f"{_fmt(t['minutes'][r]) if r in t['minutes'] else '–'} |")
    L.append("")

    L += ["## System Usability Scale", ""]
    if t["sus"]:
        v = list(t["sus"].values())
        L.append(f"SUS answered by {len(v)} of {n}. Median **{_fmt(median(v))}**, range "
                 f"{_fmt(min(v))}–{_fmt(max(v))}. With this n, no mean or confidence interval is reported. "
                 "The Uzbek wording is the researcher's own, unvalidated translation.")
    else:
        L.append("No SUS answers yet.")
    L.append("")

    L += ["## Comprehension of the payment model", ""]
    for key, label in (("t12", "T12 (worker finds the commission charged)"),
                       ("t13", "T13 (hirer knows the wage and that it is paid outside the app)")):
        vals = t[key]
        scorable = [v for v in vals.values() if v is not None]
        L.append(f"- {label}: {sum(1 for v in scorable if v)} of {len(scorable)} correct"
                 + (" · " + ", ".join(f"{r} {_yes_no(v)}" for r, v in vals.items()) if vals else ""))
    L.append("")

    if t["minutes"]:
        m = list(t["minutes"].values())
        L += ["## Session time (context only)", "",
              f"From account creation to last recorded action: median {_fmt(median(m))} min, "
              f"range {_fmt(min(m))}–{_fmt(max(m))} min. Participants waited for each other, so this "
              "is not time on task.", ""]

    L += ["## Usability problem candidates", "",
          "The researcher merges duplicates and gives each a severity from 0 to 4 (Nielsen).", ""]
    for e in t["help_log"]:
        L.append(f"- [help log {e['time']}] {e['role']} {e['task']}: {e['note']}")
    for (r, task), o in t["outcome_of"].items():
        if o in ("failed", "assisted"):
            detail = people[r]["tasks"][task].get("detail") or ""
            L.append(f"- [{o}] {r} {task} {TASK_NAMES[task]}" + (f": {detail}" if detail else ""))
    for r, ans in t["open_answers"].items():
        if ans.get("B"):
            L.append(f"- [questionnaire B] {r}: {ans['B']}")
    L.append("")

    L += ["## Limitations", "",
          "- Convenience sample: the participants are the researcher's friends and students, "
          "role-playing hirers and workers.",
          "- Remote session: nobody watched the screens. Problems a participant solved alone and did "
          "not mention are not recorded.",
          "- The Uzbek SUS wording has not been validated.",
          "- The server is in France; participants' accounts are deleted by 31 January 2027.",
          "- This says nothing about RQ1–RQ3 (real day-labour markets, ledger correctness under "
          "concurrency, how real hirers choose).", ""]
    return "\n".join(L)


def main(base=None):
    base = Path(base or Path(__file__).resolve().parent.parent) / "data"
    paths = {k: base / f for k, f in (("evidence", "evidence.json"), ("answers", "answers.txt"),
                                      ("help", "help-log.txt"))}
    missing = [str(p) for p in paths.values() if not p.exists()]
    if missing:
        sys.exit("Missing: " + ", ".join(missing) + "\n(an empty help-log.txt is fine if nobody needed help)")
    evidence = json.loads(paths["evidence"].read_text(encoding="utf-8"))
    t = tally(evidence, parse_answers(paths["answers"].read_text(encoding="utf-8")),
              parse_help_log(paths["help"].read_text(encoding="utf-8")))
    out = base / "results.md"
    out.write_text(render(t, evidence), encoding="utf-8")
    print(f"{t['unaided']}/{t['attempts']} unaided, SUS n={len(t['sus'])} -> {out}")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else None)
