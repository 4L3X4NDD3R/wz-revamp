#!/usr/bin/env bash
# Deploy the open.mp server to the EC2 (run from Git Bash in the repo root).
#
#   server/scripts/deploy/deploy-ec2.sh            # build + upload + restart
#   server/scripts/deploy/deploy-ec2.sh --dry-run  # build + stage only
#
# What it ships: production gm.amx (WZ_PROD), CEF UI build, Cef.so (omp-cef,
# x86 Linux), PawnPlus/mysql plugins, custom models, season data and a
# production config.json (local config + the EC2 rcon/plugin names).
# Before touching anything it backs up the DB and the server folder on the EC2
# into ~/backups.
set -euo pipefail

HOST="${WZ_HOST:-ubuntu@54.21.18.16}"
KEY="${WZ_KEY:-server/wz.pem}"
REMOTE_DIR="openmp/Server"
CEF_VERSION="v1.4.0"

ROOT="$(git rev-parse --show-toplevel)"
SRV="$ROOT/server"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
DRY=0; [[ "${1:-}" == "--dry-run" ]] && DRY=1

# ssh refuses keys readable by others; use a private copy.
KEYCOPY="$STAGE/key.pem"
cp "$KEY" "$KEYCOPY"; chmod 600 "$KEYCOPY" 2>/dev/null || true
if command -v icacls >/dev/null; then
  icacls "$(cygpath -w "$KEYCOPY")" /inheritance:r /grant:r "$USERNAME:(R)" >/dev/null
fi
SSH=(ssh -i "$KEYCOPY" -o BatchMode=yes -o StrictHostKeyChecking=accept-new "$HOST")

# Production MySQL credentials are not in git (see db_credentials.example.inc).
if [[ ! -f "$SRV/gamemodes/modules/db_credentials.inc" ]]; then
  echo "Missing server/gamemodes/modules/db_credentials.inc (copy db_credentials.example.inc and fill it in)." >&2
  exit 1
fi

echo "==> Building CEF UI"
(cd "$SRV/cef" && npm run build --silent)

echo "==> Compiling production gamemode"
mkdir -p "$STAGE/out/gamemodes"
(cd "$ROOT" && ./server/qawno/pawncc.exe gm.pwn -Dserver/gamemodes '-;+' '-(+' -d3 WZ_PROD=1 \
  "-o$(cygpath -w "$STAGE/out/gamemodes/gm.amx")") | tail -3

echo "==> Fetching omp-cef $CEF_VERSION (Linux x86)"
curl -fsSL -o "$STAGE/cef.zip" \
  "https://github.com/aurora-mp/omp-cef/releases/download/$CEF_VERSION/cef-omp-$CEF_VERSION-x86.zip"
mkdir -p "$STAGE/cef" "$STAGE/out/components" "$STAGE/out/plugins" "$STAGE/out/scriptfiles"
unzip -q -o "$STAGE/cef.zip" -d "$STAGE/cef"
cp "$STAGE/cef/components/Cef.so" "$SRV/components/cef.cfg" "$STAGE/out/components/"

echo "==> Staging files"
cp "$SRV/plugins/PawnPlus.so" "$SRV/plugins/mysql.so" "$STAGE/out/plugins/"
cp -r "$SRV/scriptfiles/cef" "$SRV/scriptfiles/season" "$STAGE/out/scriptfiles/"
cp -r "$SRV/models" "$STAGE/out/models"

echo "==> Production config.json"
"${SSH[@]}" "cat $REMOTE_DIR/config.json" > "$STAGE/remote-config.json"
python - "$SRV/config.json" "$STAGE/remote-config.json" "$STAGE/out/config.json" <<'PY'
import json, sys
cfg = json.load(open(sys.argv[1], encoding="utf-8"))
remote = json.load(open(sys.argv[2], encoding="utf-8"))
# Linux build of ColAndreas is the static one; PawnPlus is new.
cfg["pawn"]["legacy_plugins"] = ["streamer", "samp_bcrypt", "ColAndreas_static", "mysql", "requests", "PawnPlus"]
for key in ("rcon", "banners", "logo", "website"):
    if key in remote:
        cfg[key] = remote[key]
cfg.setdefault("cef", {})["debug"] = False
# Model downloads must listen on all interfaces (empty = 127.0.0.1 only), and
# clients must be told the public IP: without public_addr the server advertises
# http://0.0.0.0:7777/ and players see the base skin instead of custom models.
cfg["artwork"]["web_server_bind"] = "0.0.0.0"
cfg["network"]["public_addr"] = "54.21.18.16"
json.dump(cfg, open(sys.argv[3], "w", encoding="utf-8"), indent=4, ensure_ascii=False)
PY

(cd "$STAGE/out" && tar -czf "$STAGE/deploy.tar.gz" .)
echo "    package: $(du -h "$STAGE/deploy.tar.gz" | cut -f1)"
if [[ $DRY == 1 ]]; then
  (cd "$STAGE/out" && find . -type f | sort)
  echo "Dry run: nothing uploaded."
  exit 0
fi

echo "==> Uploading"
scp -i "$KEYCOPY" -o BatchMode=yes "$STAGE/deploy.tar.gz" "$HOST:/tmp/wz-deploy.tar.gz"

echo "==> Backup, stop, apply, start"
"${SSH[@]}" 'bash -s' <<EOF
set -e
# mysql.so (R41-4) needs 32-bit zlib.
dpkg -s zlib1g:i386 >/dev/null 2>&1 || sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq zlib1g:i386 >/dev/null
ts=\$(date +%Y%m%d-%H%M)
mkdir -p ~/backups
sudo mysqldump --single-transaction --routines --triggers wz_db | gzip > ~/backups/wz_db-\$ts.sql.gz
tar -czf ~/backups/server-\$ts.tar.gz -C ~/openmp --exclude=Server/logs --exclude=Server/scriptfiles/logs Server
# The disk is small (8 GB): keep the 3 newest backups of each kind.
ls -1t ~/backups/server-*.tar.gz 2>/dev/null | tail -n +4 | xargs -r rm -f
ls -1t ~/backups/wz_db-2*.sql.gz 2>/dev/null | tail -n +4 | xargs -r rm -f
~/control_gta.sh stop || true
# Shutdown takes ~5s. Starting before the old process exits leaves omp-cef
# without its UDP port (7779) and the CEF UI silently stops working.
for _ in \$(seq 1 60); do pgrep -x omp-server >/dev/null || break; sleep 0.5; done
tar -xzf /tmp/wz-deploy.tar.gz -C ~/$REMOTE_DIR
rm -f /tmp/wz-deploy.tar.gz
n=\$(wc -l < ~/$REMOTE_DIR/log.txt)
~/control_gta.sh start
sleep 15
echo "--- log (startup checks):"
tail -n +\$((n+1)) ~/$REMOTE_DIR/log.txt | grep -E "Network Server|plugin.mysql|clan_skins|Web server|Could not load|\[Error\]" || true
sudo ss -lnup | grep -q ':7779 ' && echo "CEF UDP 7779: OK" || echo "WARNING: CEF UDP 7779 is not listening"
EOF
