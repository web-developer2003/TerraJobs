#!/usr/bin/env bash
# Server side of the remote usability session (PROTOCOL.md section 9). Run from docs/usability-test/.
#
#   tools/collect.sh credit   "2026-12-10 15:00"        credit 100,000 so'm to each worker who registered
#   tools/collect.sh evidence "2026-12-10 15:00" [H2]   write data/evidence.json (H2 = confederate)
#   tools/collect.sh evidence-scenario                   dry run on the automated scenario accounts
#
# The time is the session start in Tashkent time (UTC+5): only accounts created after it are read.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
data="$here/../data"
mkdir -p "$data"
target=${TERRAJOBS_SSH:-root@167.86.97.195}

header() {  # header SINCE SELECT CONFEDERATE_CSV DRY -> Python assignments, safely quoted
  python3 - "$@" <<'PY'
import sys, datetime
since, select, conf, dry = sys.argv[1:5]
if select == "scenario":
    iso = since
else:
    iso = datetime.datetime.strptime(since, "%Y-%m-%d %H:%M").isoformat() + "+05:00"
print(f"SINCE = {iso!r}\nSELECT = {select!r}\nCONFEDERATE = {[c for c in conf.split(',') if c]!r}\nDRY = {dry == '1'!r}")
PY
}

run() {  # run SCRIPT SINCE SELECT CONF DRY -> JSON on stdout
  local script=$1; shift
  { header "$@"; cat "$here/$script"; } |
    ssh -o BatchMode=yes -o ConnectTimeout=20 "$target" "docker exec -i handsman-web python manage.py shell" |
    sed -n 's/^OUT://p'
}

case "${1:-}" in
  credit)
    [ -n "${2:-}" ] || { echo "usage: $0 credit \"YYYY-MM-DD HH:MM\"" >&2; exit 2; }
    out=$(run credit_server.py "$2" names "" "${DRY:-0}")
    [ -n "$out" ] || { echo "No answer from the server." >&2; exit 1; }
    python3 -c 'import json,sys; r=json.loads(sys.argv[1]); print(("DRY RUN: would credit " if r["dry_run"] else "Credited 100,000 so'"'"'m: ") + (", ".join(r["credited"]) or "nobody new")); print("Already credited:", ", ".join(r["already"]) or "none"); [print("Skipped:", s) for s in r["skipped"]]' "$out"
    ;;
  evidence)
    [ -n "${2:-}" ] || { echo "usage: $0 evidence \"YYYY-MM-DD HH:MM\" [CONFEDERATE]" >&2; exit 2; }
    out=$(run evidence_server.py "$2" names "${3:-}" 0)
    [ -n "$out" ] || { echo "No answer from the server." >&2; exit 1; }
    printf '%s\n' "$out" | python3 -m json.tool > "$data/evidence.json"
    echo "Wrote $data/evidence.json"
    ;;
  evidence-scenario)
    out=$(run evidence_server.py "2026-12-09T08:50:00+00:00" scenario "" 0)
    [ -n "$out" ] || { echo "No answer from the server." >&2; exit 1; }
    printf '%s\n' "$out" | python3 -m json.tool > "$data/evidence-scenario.json"
    echo "Wrote $data/evidence-scenario.json"
    ;;
  credit-scenario-dry)
    out=$(run credit_server.py "2026-12-09T08:50:00+00:00" scenario "" 1)
    echo "$out"
    ;;
  *)
    sed -n '2,9p' "$0"; exit 2 ;;
esac
