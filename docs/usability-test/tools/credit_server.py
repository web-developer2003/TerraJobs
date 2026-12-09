# Runs inside the TerraJobs Django shell (piped in by tools/collect.sh, which first sets SINCE,
# SELECT and DRY). Gives every participant worker 100,000 so'm of test credit, the stand-in
# for Click/Payme in PROTOCOL.md section 4, step 4. Uses the same path as Django admin's manual
# top-up. Idempotent: a worker who already has a manual top-up is skipped. Prints "OUT:" + JSON
# with role codes only.
import json
import re
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.utils import timezone
from django.utils.dateparse import parse_datetime

from wallet import services as wallet_services
from wallet.models import TopUp

U = get_user_model()
since = parse_datetime(SINCE)  # noqa: F821
AMOUNT = Decimal("100000")
CODE_RE = re.compile(r"\b([W])\s*-?\s*([1-3])\b", re.I)
admin = U.objects.filter(is_superuser=True).order_by("pk").first()

qs = U.objects.filter(created_at__gte=since, is_superuser=False, role="worker").order_by("created_at")
qs = qs.filter(last_name="(avto)") if SELECT == "scenario" else qs.exclude(last_name="(avto)")  # noqa: F821
result = {"credited": [], "already": [], "skipped": []}
for u in qs:
    if SELECT == "scenario":  # noqa: F821
        code = u.first_name
    else:
        m = CODE_RE.search(f"{u.first_name} {u.last_name}")
        code = (m.group(1) + m.group(2)).upper() if m else None
    if not code:
        result["skipped"].append({"user_id": u.pk, "reason": "no worker role code in the name"})
        continue
    if not u.is_email_verified:
        result["skipped"].append({"code": code, "reason": "email code not confirmed yet"})
        continue
    wallet = u.wallet
    if TopUp.objects.filter(wallet=wallet, provider=TopUp.Provider.MANUAL).exists():
        result["already"].append(code)
        continue
    if not DRY:  # noqa: F821
        t = TopUp.objects.create(wallet=wallet, amount=AMOUNT, provider=TopUp.Provider.MANUAL,
                                 status=TopUp.Status.PAID, paid_at=timezone.now())
        wallet_services.top_up(wallet, AMOUNT, reference=f"manual-topup-{t.pk}",
                               note="Usability test credit (not real money)", created_by=admin)
    result["credited"].append(code)
result["dry_run"] = bool(DRY)  # noqa: F821
print("OUT:" + json.dumps(result))
