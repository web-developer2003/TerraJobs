#!/usr/bin/env bash
# ============================================================================
# TerraJobs BACKEND deploy — mahalliy mashinadan ishlaydi (Mac).
#   rsync (local -> server)  ->  Docker image rebuild  ->  web restart  ->  verify
#
# Faqat backend. TEGMAYDI: moiti, Postgres DB volume, .envs (server sirlari),
# media/static (host mount). django /start konteyner startida migrate qiladi.
#
# Talab: `ssh moiti-server` ishlashi (SSH kalit sozlangan).
# Ishlatish:  ./scripts/deploy-backend.sh
# ============================================================================
set -euo pipefail

SERVER=moiti-server
REMOTE=/home/ubuntu/handsman/backend
LOCAL="$(cd "$(dirname "$0")/../backend" && pwd)"

say() { echo; echo "════════════════════════════════════════════"; echo ">>> $1"; echo "════════════════════════════════════════════"; }

say "1/3  rsync: $LOCAL  ->  $SERVER:$REMOTE"
rsync -az --stats \
  --exclude='.git' --exclude='.venv' --exclude='__pycache__' --exclude='*.pyc' \
  --exclude='*.sqlite3' --exclude='.DS_Store' --exclude='staticfiles' \
  --exclude='media/' --exclude='.env' --exclude='.envs' --exclude='tests' \
  "$LOCAL/" "$SERVER:$REMOTE/"

say "2/3  server: image rebuild + web restart (DB/postgres/redis tegilmaydi)"
ssh "$SERVER" bash -s <<'EOF'
set -euo pipefail
cd /home/ubuntu/handsman/backend
CO="docker compose -f docker-compose.prod.yml"
$CO build handsman-web
$CO up -d handsman-web
sleep 12
echo "-- holat --"; $CO ps
EOF

say "3/3  verify (tashqi HTTPS)"
ok=1
for p in /admin/ /api/; do
  code=$(curl -s -o /dev/null -w '%{http_code}' "https://api-handsman.devarkdev.uz$p" || echo 000)
  printf "  https %-8s -> %s\n" "$p" "$code"
  case "$p:$code" in "/admin/:302"|"/api/:401") ;; *) ok=0 ;; esac
done
echo ""
if [ "$ok" = 1 ]; then
  echo "✅ DEPLOY OK — https://api-handsman.devarkdev.uz jonli"
else
  echo "⚠️  Kutilmagan javob — server loglarini tekshiring:"
  echo "   ssh $SERVER 'cd $REMOTE && docker compose -f docker-compose.prod.yml logs --tail=60 handsman-web'"
  exit 1
fi
