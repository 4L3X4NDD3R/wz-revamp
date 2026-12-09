# OG Warzone monorepo

open.mp (SA-MP 0.3.DL compatible) server with its own launcher, in-game CEF
interfaces and a public website.

- **New here? Start with [`docs/ONBOARDING.md`](docs/ONBOARDING.md)** (requirements,
  local setup, what touches production).
- Full reference (every system, deploy, known pitfalls): [`CLAUDE.md`](CLAUDE.md).

```
server/      open.mp runtime, Pawn gamemode, CEF webviews (server/cef), scripts
launcher/    Tauri 1 launcher + warzone-client (warzone.asi, Rust, 32-bit)
web/         public website in production (plain HTML/JS + PHP API)
web-app/     old Next.js site, local/reference only (not in production)
docs/        season design docs and onboarding
```

Quick start (details in the onboarding guide):

```bash
npm install
npm run db:up                                                   # MySQL 5.7 + Adminer (localhost:8080)
./server/qawno/pawncc.exe gm.pwn -Dserver/gamemodes '-;+' '-(+' -d3
cd server/cef && npm run build && cd ../..
cd server && ./omp-server.exe
```

Secrets (`*.pem`, `*.key`, `.env*`, `server/gamemodes/modules/db_credentials.inc`)
are never committed; see the "Secretos" section of the onboarding guide.
