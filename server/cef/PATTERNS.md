# Warzone CEF â€” implementation patterns

Guide for adding new CEF UIs to this gamemode. Covers architecture and patterns learned from auth + backpack â€” not feature-specific recipes.

Related:

- Build / layout: [`cef/README.md`](./README.md)
- Client CEF bundle: [`launcher/client-mods/CEF-RELEASE.md`](../../launcher/client-mods/CEF-RELEASE.md)

---

## 1. Architecture (current)

```
  Client: omp-cef + warzone-client.dll
    - CEF Overlay2D
    - RPC 222 WZ_AUTH / RPC 223 WZ_CEF_READY (D3D handoff)
           |
           |  events (CEF_Emit / RegisterEvent)
           v
  Pawn
    cef_core.pwn       -> one browser lifecycle
    <feature>_cef.pwn  -> open/close/state/keys for that UI
           |
           |  auth:init / backpack:init / ...
           v
  React SPA  scriptfiles/cef/ui  (http://cef/ui/index.html)
    App.tsx shell switches views; each feature is a component
```

**Hard rule:** one Overlay2D browser per player (`BROWSER_UI`). Do **not** create a new CEF browser per feature. Add a React view + Pawn module that emits events on the shared browser.

| Layer | Path | Role |
|-------|------|------|
| Browser IDs / forwards | `gamemodes/modules/cef/cef_browsers.pwn` | `BROWSER_UI`, URL, API forwards |
| Lifecycle | `gamemodes/modules/cef/cef_core.pwn` | Ensure / Show / Hide / Destroy, `ui:ready` |
| Feature Pawn | `gamemodes/modules/systems/ui/<feature>_cef.pwn` | Open, close, keys, domain events |
| Feature React | `cef/webviews/<feature>/` imported by `webviews/ui` | UI component |
| Shell | `cef/webviews/ui/src/App.tsx` | View switch + idle/blank frames |
| Shared bridge | `cef/webviews/shared/` | `CefProvider`, `useCef`, theme |
| Runtime assets | `scriptfiles/cef/ui/` | Built output only |

Create-once: `OnCefReady` -> `Cef_EnsureBrowser` (hidden). Features only `Show` / `Hide` + events. Destroy on disconnect (and GM exit).

---

## 2. UI kinds: focused screen vs HUD

Pick a mode up front. Mixing them without care causes freeze bugs, stuck focus, or "double open" flashes.

### A. Focused screen (modal)

**Examples:** login/register, future menus that fully take over input.

| Concern | Pattern |
|---------|---------|
| Player control | `TogglePlayerControllable(playerid, 0)` while open |
| CEF focus | `Cef_ShowBrowser(playerid, ...)` -> `FocusBrowser(true)` |
| Chat | `CEF_ToggleChatInput(playerid, false)` while open |
| Close keys | Prefer **JS** (`Escape`, letters) -> `emit("<feature>:close")`. Game `KEY_*` often never reach Pawn while CEF is focused |
| Show timing | **Show-after-ready** (see section 3) |
| After close framebuffer | Switch shell to **`blank` (black)** if the next show must not flash the old UI (auth does this) |
| Overlay auth option | `Cef_ShowBrowser(playerid, true)` = black TextDraw + hide HUD |

### B. Interactive HUD (game still "in" CEF)

**Examples:** backpack item picker.

| Concern | Pattern |
|---------|---------|
| Player control | Freeze only while the panel is interactive |
| CEF focus | Focused while navigating; **unfocus** when leaving interactive mode |
| Keyboard | Focus trap (hidden `<input>`) + JS keydown; **Pawn key backup** for arrows / confirm (GTA eats many keys before CEF) |
| Close | JS emits `<feature>:close` only (never also `use "close"`). Pawn `OnPlayerKeyStateChange` as fallback when focus is lost |
| Debounce | Stamp `GetTickCount` on CEF close so the same Y/N edge does not Hide then immediately Open |

### C. Passive overlay / toast (no focus)

**Examples:** use banners after item use, calling card death toast (`callingcard:show`), progress hints.

Calling cards: banners at `./calling-cards/banners/{key}.webp` (4:1, `object-fit: cover`); clan badges at `./calling-cards/clans/{slug}.png` with tag+color fallback. Menu is a focused view (`/callingcard`); toast is passive on the victim.

| Concern | Pattern |
|---------|---------|
| Player control | **Do not freeze** (or unfreeze immediately when entering this mode) |
| CEF focus | `CEF_FocusBrowser(..., false)` |
| Chat | `CEF_ToggleChatInput(playerid, true)` if the player should type |
| Hit-testing | Root container `pointer-events: none` so the game receives clicks |
| Browser visibility | May stay visible for the toast; hide when the timer ends |
| Shell idle | Prefer **`idle` (transparent)** after HUD close so the next Show is not a black flash |

**Rule of thumb:**

- Player must move/shoot while UI is on screen -> passive overlay.
- Player must type or click a form -> focused screen.
- Short browse-then-return menu -> interactive HUD, optionally dropping into a passive banner.

---

## 3. Show-after-ready (avoid white/black flash)

Never `Cef_ShowBrowser` before the React view has something meaningful to paint.

```
Pawn (browser still hidden)
  -> EnsureBrowser (if needed)
  -> Emit "<feature>:init" + payload
  -> Wait for "<feature>:ready"  OR  short deferred Show timer
  -> Cef_ShowBrowser(...)
```

Why the deferred timer matters: **client -> server events often do not arrive while the browser is hidden**. Auth can wait on `auth:ready`; backpack also schedules a ~200 ms fallback Show so the player is never frozen with a blank overlay.

**Do not** emit `ready` from every `init` handler if that would call Show again and re-send `init` (infinite Show storm).

Shell `ui:ready` (once per browser life) gates auth open together with plugin ready + D3D ready (launcher RPC 223 / fallback).

---

## 4. Close and framebuffer hygiene

| Leaving | Shell view | Why |
|---------|------------|-----|
| Auth | `blank` (solid black) | Kills login pixels in the CEF framebuffer |
| Interactive HUD | `idle` (transparent) | Next HUD Show should not flash black |
| Passive banner end | Hide browser + idle/unmount | Clear overlay |

`Cef_HideBrowser` hides **deferred** (nov 2026): omp-cef keeps drawing a hidden browser's last texture, so it first asks the shell for a transparent frame (`ui:clear` -> `ui:cleared`) and only then hides. Features just call it as before.

Close path must be **single**:

1. Client or Pawn decides to close.
2. One event: `<feature>:close` -> Pawn `Hide` -> emit `close` to unmount view -> `Cef_HideBrowser`.
3. Do **not** also send `<feature>:use "close"` from the same key handler (double Hide / reopen races).

If CEF close and `KEY_YES` can fire on the same physical key, debounce reopen (~300-400 ms).

When Hide would call `TogglePlayerControllable(1)`, skip if another system still owns the freeze (e.g. medkit timer).

### WZ chat (passive HUD that stays on)

`cef/webviews/chat` + `gamemodes/modules/systems/ui/chat_cef.pwn`. Replaces SA-MP's chat for logged-in players whose UI browser is live and `ui:ready`; everyone else keeps SA-MP's chat.

| Concern | Pattern |
|---------|---------|
| Messages | `SendClientMessage` / `SendClientMessageToAll` / `CEF_ToggleChatInput` / `CEF_ClearChat` are redirected **at compile time** (`modules/cef/cef_chat_redirect.pwn`, included before every module; real natives via `WzReal_*` aliases). WZ-chat players get `chat:msg` (color, text); SA-MP's chat stays empty (`CEF_ClearChat` on enable) but on screen for client-side messages |
| Input | SA-MP's input stays disabled. T / F6 via `CEF_SetKeyCapture` + `CEF_EnableKey` -> `OnCefPressKey` -> focus + `chat:open`. Browser answers `chat:send` (text) / `chat:close`. ESC: `CEF_ESCAPE_MENU_CUSTOM` while typing, the page gets `cef:escape_menu` |
| Panels | Features keep calling `CEF_ToggleChatInput(false/true)`; with the WZ chat on it only records whether typing is allowed (and closes an open input). The shell shows the chat in `idle` / `backpack` only |
| Browser | Stays visible (transparent) while the WZ chat is on: `Cef_HideNow` skips the real hide |
| Sending | `/cmd` -> `PC_CommandExists`, then the command's `pc_cmd_*` public is started from a 0 ms timer (`WzChat_RunServerCommand`; never `PC_EmulateCommand` inside the omp-cef event, see anti-patterns); not a server command -> `warzone.asi` (WZ-UI 7 / RPC 227); text -> `WzChat_ProcessText`, the same dispatcher `OnPlayerText` uses (admin `!`, company `$`, local/clan chat; see anti-patterns). UTF-8 from the page is folded back to cp1252 |
| Client commands | The page handles `/fontsize` (-3..5), `/pagesize` (10..20), `/timestamp` and `/q`/`/quit` (`cef.exitGame`) itself (settings in `localStorage`). The rest of SA-MP's client commands (`/headmove`, `/fpslimit`, `/dl`, `/rcon`...) go server -> `warzone.asi` (WZ-UI 7, `client_cmd.rs`), which runs them from SA-MP's `CInput` table and answers with RPC 227 (`chat_client_cmd.pwn`); no answer in 1.5 s = unknown command |
| SA-MP's own lines | Screenshot taken, client command answers...: with the WZ chat on, the server sends WZ-UI 8 and `warzone.asi` (`chat_forward.rs`) hooks `CChat::AddEntry` (`samp.dll+0x67650`), keeps the line out of SA-MP's chat and sends it as RPC 228; the server emits it as `chat:msg`. Off when the connection drops |
| Unknown commands | `WzChat_UnknownCommand` for both chats (Pawn.CMD `OnPlayerCommandPerformed` result -1 in SA-MP's chat) |
| Size | Font follows screen height (`clamp(12px, 1.7vh, 30px)`, `/fontsize` steps of 10%), everything else in `em` |
| Preview | `npm run dev` in `webviews/ui` -> `?demo=chat` (fake traffic, T opens) |

---

## 5. Adding a new feature (checklist)

### Pawn

1. Create `gamemodes/modules/systems/ui/<feature>_cef.pwn`.
2. `#include` it from `gm.pwn` after `cef_core.pwn`.
3. Register events in `OnGameModeInit`:
   - `"<feature>:ready"`, `"<feature>:close"`, plus domain events.
4. Open stock:
   - Gate with `Cef_IsPlayerReady` / browser live as needed.
   - Set feature flags, freeze if focused mode.
   - `Cef_EnsureBrowser` -> emit `<feature>:init` while hidden -> show on ready / deferred timer.
5. Hide stock:
   - Clear timers/flags, emit `<feature>:close`, `Cef_HideBrowser`, restore control/chat appropriately.
6. Destroy stays in `cef_core` on disconnect â€” do not destroy the shared browser per feature.
7. Export an `IsUiActive`-style stock if other systems must block hotkeys.

### React

1. Add source under `cef/webviews/<feature>/` (or a page under an existing package).
2. Wire Vite alias in `webviews/ui` if needed (`@feature`).
3. In `App.tsx`:
   - Extend `UiView`.
   - `on("<feature>:init", ...)` -> set view + payload.
   - `on("<feature>:close", ...)` -> `blank` or `idle` per section 4.
4. On mount (when visible + bridge ready): `emit("<feature>:ready")` once for show-after-ready.
5. Use `useCef()` from `@shared/CefProvider` only â€” do not invent a second bridge.

### Build

```bash
cd server/cef && npm run build
# -> server/scriptfiles/cef/ui/
```

Dev: `cd server/cef/webviews/ui && npm run dev` + `#define CEF_AUTH_DEV` in the gamemode.

---

## 6. Event naming

```
<feature>:init      server -> client   open / payload
<feature>:ready     client -> server   view mounted, safe to Show
<feature>:close     both               request or confirm teardown
<feature>:<action>  domain-specific    (submit, use, nav, ...)
ui:ready            client -> server   shell bridge once
```

Payloads: prefer short strings (`"3|1|2"`, `"medkit|3000"`) for Pawn `Argument_String`. Keep parsing tolerant.

Register every client -> server event with `CEF_RegisterEvent` before use.

---

## 7. Keyboard patterns

| Situation | Approach |
|-----------|----------|
| Focused form | Real `<input>` / `<button>`; browser focus is enough |
| Menu while CEF focused | Hidden focus-trap `<input>` + `keydown` (capture). Letters like A/D/Y work here |
| Same menu, GTA eating arrows | Pawn `OnPlayerKeyStateChange` -> `CEF_EmitEvent(..., "<feature>:nav", ...)` |
| Close while focused | Handle Escape / toggle keys in **JS**; Pawn keys as backup only |
| Passive banner | No key handling; `pointer-events: none`; focus already false |

Avoid binding the same physical key in JS **and** Pawn to opposite actions without debounce.

---

## 8. Launcher / D3D gate (auth-class UIs)

Warzone injects `warzone-client.dll`:

- RPC **222** â€” launcher auth handshake.
- RPC **223** â€” CEF/D3D ready after splash; server must **not** do heavy work inside the RakNet RPC callback (defer with `SetTimerEx(..., 0, ...)`).

Do not show login CEF until:

1. omp-cef player ready
2. Browser created / live
3. D3D signal (RPC 223 or timed fallback)
4. Shell `ui:ready`
5. View `auth:ready` (show-after-ready)

Gameplay HUDs that open later usually only need (1)+(2)+ feature ready/deferred show. Still never Show before paint.

---

## 9. Anti-patterns (do not)

| Anti-pattern | What happens |
|--------------|--------------|
| New `CEF_CreateBrowser` per feature | Multiple overlays, teardown races, wrong focus |
| Show before init/paint | White flash, last framebuffer (e.g. login) on first HUD open |
| Close via two events on one key | Hide then Open, or double Hide |
| Rely only on `*:ready` while hidden | Player frozen, UI never shown |
| Leave FocusBrowser true for toasts | Player "frozen" / keys stolen though controllable |
| Full-screen div with pointer events during toast | Clicks never reach the game |
| Unfreeze in Hide while another system owns freeze | Animation cancelled early |
| Heavy Pawn in custom RakNet RPC | AMX invalid memory access |
| Recreate browser every open | `creates` climbs; flashes and leaks |
| Calling a callback that only has `hook` handlers (`OnPlayerText`) from an omp-cef event, with `CallLocalFunction` or `pawn_call_public` | pp-hooks made it a PawnPlus virtual callback; the call hits a bad public index: "bad entry point", then "Stack underflow" in every timer. Put the logic in stocks and call those |
| `PC_EmulateCommand` (or any call that may reach `AwaitDialog` / `await`) inside an omp-cef event | PawnPlus cannot pause a script inside a native call: the server crashes (`/c` from the WZ chat). Start it from a timer instead |
| pp-hooks `hook native ...` | Untested in this gamemode; wrap natives with the compile-time redirect pattern instead (`cef_chat_redirect.pwn`) |

---

## 10. Minimal Pawn skeleton (new feature)

```pawn
#include <YSI_Coding/y_hooks>

new bool:g_FeatureOpen[MAX_PLAYERS];
new g_FeatureShowTimer[MAX_PLAYERS];

#define FEATURE_SHOW_DELAY_MS (200)

hook OnGameModeInit()
{
    CEF_RegisterEvent("feature:ready", "OnCefFeatureReady");
    CEF_RegisterEvent("feature:close", "OnCefFeatureClose");
    return 1;
}

stock Feature_Open(playerid)
{
    if (g_FeatureOpen[playerid] || !Cef_IsPlayerReady(playerid))
        return 0;

    g_FeatureOpen[playerid] = true;
    TogglePlayerControllable(playerid, 0); // omit for passive HUD

    Cef_EnsureBrowser(playerid);
    if (Cef_IsBrowserLive(playerid))
        CEF_EmitEvent(playerid, BROWSER_UI, "feature:init", CEF_STR("..."));

    if (g_FeatureShowTimer[playerid])
        KillTimer(g_FeatureShowTimer[playerid]);
    g_FeatureShowTimer[playerid] =
        SetTimerEx("Feature_ShowDeferred", FEATURE_SHOW_DELAY_MS, false, "i", playerid);
    return 1;
}

stock Feature_Hide(playerid)
{
    if (!g_FeatureOpen[playerid])
        return 0;

    g_FeatureOpen[playerid] = false;
    if (g_FeatureShowTimer[playerid])
    {
        KillTimer(g_FeatureShowTimer[playerid]);
        g_FeatureShowTimer[playerid] = 0;
    }

    if (Cef_IsBrowserLive(playerid))
        CEF_EmitEvent(playerid, BROWSER_UI, "feature:close");

    Cef_HideBrowser(playerid, false);
    TogglePlayerControllable(playerid, 1);
    return 1;
}

forward Feature_ShowDeferred(playerid);
public Feature_ShowDeferred(playerid)
{
    g_FeatureShowTimer[playerid] = 0;
    if (!g_FeatureOpen[playerid])
        return 0;
    Cef_ShowBrowser(playerid, false); // true only for auth-like overlay
    return 1;
}

forward OnCefFeatureReady(playerid, browserid);
public OnCefFeatureReady(playerid, browserid)
{
    #pragma unused browserid
    if (g_FeatureOpen[playerid])
        Cef_ShowBrowser(playerid, false);
    return 1;
}

forward OnCefFeatureClose(playerid, browserid);
public OnCefFeatureClose(playerid, browserid)
{
    #pragma unused browserid
    Feature_Hide(playerid);
    return 1;
}
```

Shell side: add view branch + `feature:init` / `feature:close` handlers; emit `feature:ready` after mount.

---

## 11. Decision cheat sheet

```
Need typing / full attention?
  YES -> Focused screen (2A), show-after-ready, blank on close if framebuffer matters
  NO  ->
      Need click/keyboard menu briefly?
        YES -> Interactive HUD (2B), focus trap + Pawn nav backup, idle on close
        NO  -> Passive overlay (2C), no focus, pointer-events none, no freeze
```

When in doubt: start as interactive HUD, extract toasts to passive overlay, never add a second browser.

---

## 12. Reference map (existing code)

| Topic | Look at |
|-------|---------|
| Browser lifecycle | `gamemodes/modules/cef/cef_core.pwn` |
| IDs / forwards | `gamemodes/modules/cef/cef_browsers.pwn` |
| Focused screen + D3D gate | `gamemodes/modules/systems/ui/auth_cef.pwn` |
| Focused gameplay (class select) | `gamemodes/modules/systems/ui/class_cef.pwn` + `cef/webviews/class/src/pages/ClassSelect.tsx` |
| Interactive HUD + banner toast | `gamemodes/modules/systems/ui/backpack_cef.pwn` |
| Passive toast overlay | `gamemodes/modules/systems/ui/callingcard_cef.pwn` + `CallingCardToast` |
| WZ chat (persistent HUD + input) | `gamemodes/modules/systems/ui/chat_cef.pwn` + `cef/webviews/chat/src/pages/ChatHud.tsx` |
| Shell views blank/idle/class | `cef/webviews/ui/src/App.tsx` |
| Focus trap / nav / close keys | `cef/webviews/backpack/src/pages/BackpackHUD.tsx` |
| Form focus | `cef/webviews/auth/src/pages/PasswordGate.tsx` |
| Bridge | `cef/webviews/shared/src/CefProvider.tsx` |
| RPC 222/223 deferral | `gamemodes/modules/systems/combat/launcher_auth.pwn` |
| HTML prototype (not wired) | `cef/prototypes/class-select.html` |
