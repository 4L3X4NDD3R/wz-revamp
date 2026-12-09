# Warzone web-app

Public Next.js site for Warzone. Runs on the **same VPS** as open.mp so it can:

1. Query live server status / players over UDP (`SAMP` query `i` + `c`)
2. Read lifetime tops from MySQL (`users`)
3. Generate Discord/Twitter OG player cards (`/api/og/[name]`)

Shares MySQL with the game server via the monorepo root `docker-compose.yml`.

## Local setup

```bash
cp .env.example .env.local
npm install
npm run dev
```

Open [http://localhost:3000](http://localhost:3000).

### Env vars

| Variable | Default | Purpose |
|----------|---------|---------|
| `MYSQL_HOST` | `127.0.0.1` | MySQL host |
| `MYSQL_PORT` | `3306` | MySQL port |
| `MYSQL_USER` | `root` | MySQL user |
| `MYSQL_PASSWORD` | `admin` | MySQL password |
| `MYSQL_DATABASE` | `wz_db` | Database name |
| `OMP_HOST` | `127.0.0.1` | open.mp query host |
| `OMP_PORT` | `7777` | open.mp query port |
| `NEXT_PUBLIC_SITE_URL` | `http://localhost:3000` | Absolute origin for OG meta tags |
| `NEXT_PUBLIC_LAUNCHER_DOWNLOAD_URL` | _(empty)_ | Direct URL to launcher installer |
| `ODI_IMAGE_DIR` | `./odi-images` | Folder with ODI fragment images (served only through one-use tokens) |

### Where to host the launcher file

Prefer **GitHub Releases** (versioned, stable CDN, no Drive warnings) or a **static path on the same VPS** (`/downloads/WarzoneLauncherSetup.exe` via nginx). Avoid Google Drive / MediaFire as the primary download link.

Calling-card banners live in `public/calling-cards/banners/` (synced from CEF assets).

## Routes

| Path | Description |
|------|-------------|
| `/` | Landing: brand hero, nick search, server status, tops |
| `/tops` | Redirects to `/#tops` |
| `/player/[name]` | Player preview + Open Graph metadata |
| `/api/server` | JSON status from UDP query |
| `/api/tops` | JSON tops from MySQL |
| `/api/player/[name]` | JSON player profile + weapon stats |
| `/api/og/[name]` | Compact banner OG image (700x110) |
| `/api/odi/img/[token]` | ODI fragment image; one-use token issued by the gamemode, expires in 60 s |

## VPS deploy

Build and run Node on the game VPS (MySQL stays private on localhost):

```bash
cd web-app
npm ci
npm run build
npm run start -- -p 3000
```

Use a process manager (systemd / pm2) and reverse-proxy with TLS.

### Example nginx

```nginx
server {
  listen 443 ssl http2;
  server_name warzone.example.com;

  # ssl_certificate / ssl_certificate_key ...

  location / {
    proxy_pass http://127.0.0.1:3000;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
  }
}
```

Set production env:

```bash
OMP_HOST=127.0.0.1
OMP_PORT=7777
MYSQL_HOST=127.0.0.1
NEXT_PUBLIC_SITE_URL=https://warzone.example.com
```

Ensure `enable_query` remains `true` in `server/config.json`.
