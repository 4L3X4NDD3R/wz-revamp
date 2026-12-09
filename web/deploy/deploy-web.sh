#!/usr/bin/env bash
# Publish the static site + PHP API to the EC2 (run from Git Bash in the repo root).
#
#   web/deploy/deploy-web.sh                 # site + API + Apache config
#   web/deploy/deploy-web.sh --with-launcher # also upload launcher/release/Warzone Launcher Setup.exe
#
# Layout on the EC2:
#   /var/www/wz                  site (web/public)
#   /var/www/wz/downloads        launcher installer
#   /var/www/admin/adminer.php   adminer, only reachable from localhost (SSH tunnel)
#   /etc/wz-web/config.php       DB user + password (created once on the box, never in git)
#   /var/lib/wz-web/odi-images   ODI images served by /api/odi/img/<token>
set -euo pipefail

HOST="${WZ_HOST:-ubuntu@54.21.18.16}"
KEY="${WZ_KEY:-server/wz.pem}"
ROOT="$(git rev-parse --show-toplevel)"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

KEYCOPY="$STAGE/key.pem"
cp "$KEY" "$KEYCOPY"; chmod 600 "$KEYCOPY" 2>/dev/null || true
if command -v icacls >/dev/null; then
  icacls "$(cygpath -w "$KEYCOPY")" /inheritance:r /grant:r "$USERNAME:(R)" >/dev/null
fi
SSH=(ssh -i "$KEYCOPY" -o BatchMode=yes -o StrictHostKeyChecking=accept-new "$HOST")

mkdir -p "$STAGE/pkg"
cp -r "$ROOT/web/public" "$STAGE/pkg/site"
cp "$ROOT/web/deploy/wz-web.conf" "$STAGE/pkg/"
cp -r "$ROOT/web-app/odi-images" "$STAGE/pkg/odi-images"
if [[ "${1:-}" == "--with-launcher" ]]; then
  mkdir -p "$STAGE/pkg/site/downloads"
  cp "$ROOT/launcher/release/Warzone Launcher Setup.exe" "$STAGE/pkg/site/downloads/Warzone-Launcher-Setup.exe"
fi
(cd "$STAGE/pkg" && tar -czf "$STAGE/web.tar.gz" .)
echo "==> package $(du -h "$STAGE/web.tar.gz" | cut -f1)"

scp -i "$KEYCOPY" -o BatchMode=yes "$STAGE/web.tar.gz" "$HOST:/tmp/wz-web.tar.gz"

"${SSH[@]}" 'bash -s' <<'EOF'
set -e
TMP=$(mktemp -d); tar -xzf /tmp/wz-web.tar.gz -C "$TMP"; rm -f /tmp/wz-web.tar.gz

# DB user for the site: read-only, plus marking ODI image grants as used.
if [ ! -f /etc/wz-web/config.php ]; then
  PW=$(openssl rand -hex 24)
  sudo mysql -e "CREATE USER IF NOT EXISTS 'wzweb'@'localhost' IDENTIFIED BY '$PW';
                 ALTER USER 'wzweb'@'localhost' IDENTIFIED BY '$PW';
                 GRANT SELECT ON wz_db.* TO 'wzweb'@'localhost';
                 GRANT UPDATE ON wz_db.odi_image_grants TO 'wzweb'@'localhost';"
  sudo mkdir -p /etc/wz-web
  printf "<?php\nreturn ['db_user' => 'wzweb', 'db_pass' => '%s'];\n" "$PW" | sudo tee /etc/wz-web/config.php >/dev/null
  sudo chown root:www-data /etc/wz-web/config.php; sudo chmod 640 /etc/wz-web/config.php
  unset PW
fi

# Site
sudo mkdir -p /var/www/wz/downloads
if [ -d /var/www/wz/downloads ] && [ ! -d "$TMP/site/downloads" ]; then
  mkdir -p "$TMP/site/downloads"; sudo cp -a /var/www/wz/downloads/. "$TMP/site/downloads/" 2>/dev/null || true
fi
sudo rm -rf /var/www/wz.new && sudo cp -r "$TMP/site" /var/www/wz.new
sudo rm -rf /var/www/wz.old && sudo mv /var/www/wz /var/www/wz.old && sudo mv /var/www/wz.new /var/www/wz
sudo rm -rf /var/www/wz.old
sudo chown -R root:www-data /var/www/wz && sudo find /var/www/wz -type d -exec chmod 755 {} + && sudo find /var/www/wz -type f -exec chmod 644 {} +

# ODI images
sudo mkdir -p /var/lib/wz-web/odi-images
sudo cp "$TMP"/odi-images/* /var/lib/wz-web/odi-images/
sudo chown -R root:www-data /var/lib/wz-web && sudo chmod -R a+rX,go-w /var/lib/wz-web

# Adminer out of the public web root
if [ -f /var/www/html/adminer.php ]; then
  sudo mkdir -p /var/www/admin && sudo mv /var/www/html/adminer.php /var/www/admin/adminer.php
fi

# Apache
sudo cp "$TMP/wz-web.conf" /etc/apache2/sites-available/wz-web.conf
sudo a2enmod -q headers alias >/dev/null
sudo a2ensite -q wz-web >/dev/null
sudo a2dissite -q 000-default >/dev/null 2>&1 || true
sudo apache2ctl configtest
sudo systemctl reload apache2
rm -rf "$TMP"
echo "==> site published"
EOF
