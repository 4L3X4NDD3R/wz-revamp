# Warzone CEF webviews

React + Tailwind webviews served by [omp-cef](https://github.com/aurora-mp/omp-cef) from `server/scriptfiles/cef/`.

**Implementation patterns** (focused screens, HUDs, toasts, show-after-ready, anti-patterns): see [`PATTERNS.md`](./PATTERNS.md).

## Structure

```
server/
  cef/
    webviews/ui/         # single SPA shell (auth + backpack + class + tops + stats + callingcard)
    webviews/auth/       # PasswordGate source (imported by ui)
    webviews/backpack/   # BackpackHUD source (imported by ui)
    webviews/class/      # ClassSelect source (imported by ui)
    webviews/shared/     # theme, CefProvider, cef bridge
    prototypes/          # HTML-only mocks (not wired)
    scripts/build-all.mjs
  scriptfiles/cef/ui/    # build output (runtime)
```

One Overlay2D browser loads `http://cef/ui/index.html`. Pawn switches views via `auth:*` / `backpack:*` / `class:*` / etc. events and `CEF_SetBrowserVisible`.

## Build

```bash
cd server/cef
npm run build
# or from launcher/
npm run build:cef
# or from monorepo root
npm run build:cef
```

## Dev (browser only)

```bash
cd server/cef/webviews/ui
npm run dev
```

Enable `#define CEF_AUTH_DEV` in gamemode and use `CEF_UI_DEV_URL` (`http://localhost:5173/`).

## Server

- Component: `server/components/Cef.dll`
- Include: `server/qawno/include/cef.inc`
- UDP port: game port + 2 (7777 -> 7779)

## Client install

Launcher `cef_bundle_url` downloads CEF from GitHub Releases. See `launcher/client-mods/CEF-RELEASE.md`.
