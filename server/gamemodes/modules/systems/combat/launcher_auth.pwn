// launcher_auth.pwn
//
// Server-side proof that a player connected through the Warzone Launcher.
//
// Only the Warzone Launcher injects warzone-client.dll into the game. That DLL
// sends a custom RakNet RPC right after connecting, carrying a keyed SHA-256 tag
// derived from a shared secret, the player name and a 30s time window. Players on
// any other launcher (stock open.mp/SA-MP, direct connect) cannot produce a valid
// tag, so they are kicked after a short grace period.
//
// Protocol WZ-AUTH v1 (client -> server, one way):
//   RPC id  : WZ_AUTH_RPC
//   payload : uint8  version (= WZ_AUTH_VERSION)
//             string8 tag     (uint8 length + ASCII hex, 64 chars)
//   tag     : SHA256( "WZ1|<name>|<window>" + WZ_AUTH_SECRET ) as hex
//   window  : unix_time / WZ_AUTH_WINDOW_SECS  (server accepts w-1 .. w+1)

// Protocol WZ-CEF-READY v1 (client -> server, one way):
//   RPC id  : WZ_CEF_READY_RPC (223)
//   payload : uint8 version (= 1)
// Sent after warzone-client releases its D3D9 Present hook so omp-cef can hook safely.

#include <pp-hooks>
#include <Pawn.RakNet>

forward CefAuth_SignalD3dReady(playerid);

// RakNet RPC id used for the handshake. Must match the client (warzone-client).
// Keep it out of the range SA-MP/open.mp uses for its own RPCs.
const WZ_AUTH_RPC = 222;
const WZ_CEF_READY_RPC = 223;

// Shared secret (WZ-AUTH v1). MUST match warzone-client/src/net.rs exactly.
// If this leaks, change here + net.rs, rebuild warzone-client.dll, redistribute launcher.
#define WZ_AUTH_SECRET      "tgsKuEm2TuadQWjEGWeidtulOdiNq68H5YUH6ijuOnuw4PIH"

#define WZ_AUTH_VERSION     (1)
#define WZ_CEF_READY_VERSION (1)
#define WZ_AUTH_PROTO       "WZ1"
#define WZ_AUTH_WINDOW_SECS (30)
// grace must cover dll injection + samp.dll/rakclient resolve + connection
// settle (client default 1500ms) + retries. 5000ms raced the handshake and
// kicked legit launcher users before their first RPC arrived.
// Grace must cover: dll inject + connection settle + the full CEF auth open
// flow (d3d fallback up to 8s + open delay + webview load) before the launcher
// proof can be emitted. 15s raced the slow CEF open and kicked mid-login.
#define WZ_AUTH_GRACE_MS    (30000)
#define WZ_AUTH_TAG_LEN     (64)

// Set to 0 to disable launcher auth entirely (e.g. stock open.mp launcher testing).
#define WZ_AUTH_ENABLED     1
// Set to 1 to actually kick unverified players when WZ_AUTH_ENABLED is 1.
#define WZ_AUTH_ENFORCE     1
// Skip launcher-auth kick on localhost / private LAN (local CEF/server testing).
#define WZ_AUTH_LOCALHOST_BYPASS 1

new bool:WZAuthVerified[MAX_PLAYERS];
new WZAuthTimer[MAX_PLAYERS];
// Set once the login terminal showed the "client not verified" screen; the
// kick then comes WZ_AUTH_BLOCKED_KICK_MS later instead of after the full grace.
new bool:WZAuthBlockedShown[MAX_PLAYERS];
new WZAuthConnectTick[MAX_PLAYERS];
new bool:WZAuthPendingRefresh[MAX_PLAYERS];

#define WZ_AUTH_BLOCKED_KICK_MS (10000)
// The handshake normally lands 2-7s after connecting. Until this much time has
// passed the login terminal shows "verifying" instead of "blocked".
#define WZ_AUTH_PENDING_MS      (12000)

WZ_ComputeTag(playerid, window, output[], size = sizeof(output))
{
    new name[MAX_PLAYER_NAME + 1];
    GetAccountName(playerid, name, sizeof(name));

    new msg[MAX_PLAYER_NAME + 32];
    format(msg, sizeof(msg), "%s|%s|%d", WZ_AUTH_PROTO, name, window);

    SHA256_Hash(msg, WZ_AUTH_SECRET, output, size);
}

WZ_TagMatchesWindow(playerid, window, const tag[])
{
    new expected[WZ_AUTH_TAG_LEN + 1];
    WZ_ComputeTag(playerid, window, expected, sizeof(expected));

    // case-insensitive: SHA256_Hash output case is irrelevant to us
    return strcmp(tag, expected, true) == 0;
}

WZ_MarkVerified(playerid)
{
    WZAuthVerified[playerid] = true;

    if (WZAuthTimer[playerid] != 0)
    {
        KillTimer(WZAuthTimer[playerid]);
        WZAuthTimer[playerid] = 0;
    }

    // Refresh the login terminal if it is waiting on us (or showed "blocked") so
    // the password prompt appears. Deferred: this runs inside the RPC handler,
    // where calling auth stocks corrupts the AMX stack (see WZ_CEF_READY_RPC).
    // CefAuth_SendInit is a no-op when the terminal is not open.
    WZAuthBlockedShown[playerid] = false;
    SetTimerEx("WZ_RefreshAuthScreen", 0, false, "i", playerid);
}

// Login terminal state for this client: 1 verified (or auth off), 2 still
// waiting for the handshake, 0 blocked (no handshake after WZ_AUTH_PENDING_MS).
stock WzAuth_ClientState(playerid)
{
#if !WZ_AUTH_ENABLED || !WZ_AUTH_ENFORCE
    #pragma unused playerid
    return 1;
#else
    if (WZAuthVerified[playerid])
        return 1;
    if (GetTickCount() - WZAuthConnectTick[playerid] < WZ_AUTH_PENDING_MS)
        return 2;
    return 0;
#endif
}

// The terminal is showing "verifying": re-send it once the waiting time is up,
// so it turns into "blocked" if the handshake never came.
stock WzAuth_OnPendingScreen(playerid)
{
    if (WZAuthPendingRefresh[playerid])
        return 0;
    WZAuthPendingRefresh[playerid] = true;
    new left = WZ_AUTH_PENDING_MS - (GetTickCount() - WZAuthConnectTick[playerid]) + 200;
    if (left < 200)
        left = 200;
    SetTimerEx("WZ_PendingExpired", left, false, "i", playerid);
    return 1;
}

forward WZ_PendingExpired(playerid);
public WZ_PendingExpired(playerid)
{
    WZAuthPendingRefresh[playerid] = false;
    if (IsPlayerConnected(playerid) && !WZAuthVerified[playerid])
        CefAuth_SendInit(playerid);
    return 1;
}

forward WZ_RefreshAuthScreen(playerid);
public WZ_RefreshAuthScreen(playerid)
{
    if (IsPlayerConnected(playerid))
        CefAuth_SendInit(playerid);
    return 1;
}

// Called by the login terminal when it opens for a client that has not sent
// the launcher handshake: it shows "access blocked" with no password prompt
// and the player is kicked shortly after.
stock WzAuth_OnBlockedScreen(playerid)
{
#if WZ_AUTH_ENABLED && WZ_AUTH_ENFORCE
    if (WZAuthVerified[playerid] || WZAuthBlockedShown[playerid])
        return 0;

    WZAuthBlockedShown[playerid] = true;
    if (WZAuthTimer[playerid] != 0)
        KillTimer(WZAuthTimer[playerid]);
    WZAuthTimer[playerid] = SetTimerEx("WZ_AuthTimeout", WZ_AUTH_BLOCKED_KICK_MS, false, "d", playerid);
    printf("[wz-auth] player %d sees blocked login, kick in %dms", playerid, WZ_AUTH_BLOCKED_KICK_MS);

    // Hand the keyboard back to the game now, while still connected: the
    // terminal stays on screen (unfocused) and the player can type /q. The
    // login keepalive re-disables chat input every few seconds, so stop it.
    CefAuth_StopSpawnScreenKeepAlive(playerid);
    CEF_FocusBrowser(playerid, BROWSER_UI, false);
    CEF_ToggleChatInput(playerid, true);
    SendClientMessage(playerid, 0xFF0000FF, "Debes ingresar usando el Warzone Launcher.");
    SendClientMessage(playerid, 0xFFFFFFFF, "Escribe /q para cerrar el juego y vuelve a entrar desde el launcher.");
#else
    #pragma unused playerid
#endif
    return 1;
}

ICustomRPC:WZ_AUTH_RPC(playerid, BitStream:bs)
{
    if (WZAuthVerified[playerid])
        return 1;

    new version = 0;
    BS_ReadUint8(bs, version);
    if (version != WZ_AUTH_VERSION)
    {
        printf("[wz-auth] player %d sent bad version %d", playerid, version);
        return 1;
    }

    new tag[WZ_AUTH_TAG_LEN + 1];
    BS_ReadString8(bs, tag);

    if (strlen(tag) != WZ_AUTH_TAG_LEN)
    {
        printf("[wz-auth] player %d sent malformed tag (len %d)", playerid, strlen(tag));
        return 1;
    }

    new window = gettime() / WZ_AUTH_WINDOW_SECS;

    if (WZ_TagMatchesWindow(playerid, window, tag)
        || WZ_TagMatchesWindow(playerid, window - 1, tag)
        || WZ_TagMatchesWindow(playerid, window + 1, tag))
    {
        WZ_MarkVerified(playerid);
        printf("[wz-auth] player %d verified", playerid);
    }
    else
    {
        printf("[wz-auth] player %d sent invalid tag", playerid);
    }

    return 1;
}

ICustomRPC:WZ_CEF_READY_RPC(playerid, BitStream:bs)
{
    new version = 0;
    BS_ReadUint8(bs, version);
    if (version != WZ_CEF_READY_VERSION)
    {
        printf("[wz-auth] player %d sent bad cef-ready version %d", playerid, version);
        return 1;
    }

    printf("[wz-auth] player %d d3d ready for cef", playerid);
    // NEVER call into auth stocks from this RPC — Pawn.RakNet corrupts the AMX
    // stack (playerid becomes garbage, Invalid memory access). Defer to a timer.
    SetTimerEx("WZ_CefReadyDeferred", 0, false, "i", playerid);
    return 1;
}

forward WZ_CefReadyDeferred(playerid);
public WZ_CefReadyDeferred(playerid)
{
    if (!IsPlayerConnected(playerid))
        return 0;

    CefAuth_SignalD3dReady(playerid);
    return 1;
}

forward WZ_KickNow(playerid);
public WZ_KickNow(playerid)
{
    if (IsPlayerConnected(playerid))
        Kick(playerid);
    return 1;
}

forward WZ_AuthTimeout(playerid);
public WZ_AuthTimeout(playerid)
{
    WZAuthTimer[playerid] = 0;

    if (WZAuthVerified[playerid] || !IsPlayerConnected(playerid))
        return 1;

    new name[MAX_PLAYER_NAME + 1];
    GetAccountName(playerid, name, sizeof(name));

#if WZ_AUTH_ENFORCE
    printf("[wz-auth] kicking %s (%d): no valid launcher handshake", name, playerid);
    // Without our launcher warzone.asi is not running, so the game cannot be
    // closed for them. Give the chat back (the login screen disables it) so the
    // player can read why and type /q, then kick once the messages are out.
    // Destroying the browser (not just hiding it) is what releases keyboard
    // capture; the CEF commands travel on their own channel, so the kick waits.
    Cef_HideBrowser(playerid, true);
    CEF_DestroyBrowser(playerid, BROWSER_UI);
    CEF_ToggleChatInput(playerid, true);
    SendClientMessage(playerid, 0xFF0000FF, "Debes ingresar usando el Warzone Launcher.");
    SendClientMessage(playerid, 0xFFFFFFFF, "Escribe /q para cerrar el juego y vuelve a entrar desde el launcher.");
    SetTimerEx("WZ_KickNow", 1500, false, "i", playerid);
#else
    printf("[wz-auth] WOULD kick %s (%d): no valid launcher handshake (enforce off)", name, playerid);
#endif

    return 1;
}

hook OnPlayerConnect(playerid)
{
    WZAuthVerified[playerid] = false;
    WZAuthBlockedShown[playerid] = false;
    WZAuthPendingRefresh[playerid] = false;
    WZAuthConnectTick[playerid] = GetTickCount();

#if WZ_AUTH_ENABLED
#if WZ_AUTH_LOCALHOST_BYPASS
    if (IsPlayerLocalNetwork(playerid))
    {
        WZ_MarkVerified(playerid);
        new ip[46];
        GetPlayerIp(playerid, ip, sizeof ip);
        printf("[wz-auth] player %d local/lan bypass ip=%s (cef waits for rpc 223)", playerid, ip);
        return 1;
    }
#endif

    if (WZAuthTimer[playerid] != 0)
        KillTimer(WZAuthTimer[playerid]);

    WZAuthTimer[playerid] = SetTimerEx("WZ_AuthTimeout", WZ_AUTH_GRACE_MS, false, "d", playerid);
#endif
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (WZAuthTimer[playerid] != 0)
    {
        KillTimer(WZAuthTimer[playerid]);
        WZAuthTimer[playerid] = 0;
    }

    WZAuthVerified[playerid] = false;
    WZAuthBlockedShown[playerid] = false;
    return 1;
}

// Untagged on purpose: auth_cef.pwn calls it before this file is included, and a
// `forward bool:` for a stock broke the AMX stack (PawnPlus parameter-count errors,
// stack underflow, then a crash in mysql_tquery).
stock WzAuth_IsVerified(playerid)
{
#if !WZ_AUTH_ENABLED || !WZ_AUTH_ENFORCE
    // Auth off: nobody is waiting for a handshake, so never block login on it.
    #pragma unused playerid
    return 1;
#else
    return WZAuthVerified[playerid] ? 1 : 0;
#endif
}

// Protocol WZ-UI v1 (server -> client, one way). Handled by warzone.asi
// (warzone-client/src/ui.rs). Clients without it ignore the RPC.
//   RPC id  : WZ_UI_RPC (224)
//   payload : uint8 version (= 1), uint8 command, uint8 argument
//   command 1 = chat visibility (argument 0 = hide, 1 = show)
const WZ_UI_RPC = 224;
#define WZ_UI_VERSION       (1)
#define WZ_UI_CMD_CHAT      (1)

// warzone.asi hides SA-MP's chat while the login terminal is open; call this
// with true once the player is logged in to bring it back.
stock WzUi_SetChatVisible(playerid, bool:visible)
{
    new BitStream:bs = BS_New();
    BS_WriteValue(bs,
        PR_UINT8, WZ_UI_VERSION,
        PR_UINT8, WZ_UI_CMD_CHAT,
        PR_UINT8, visible ? 1 : 0
    );
    PR_SendRPC(bs, playerid, WZ_UI_RPC);
    BS_Delete(bs);
    return 1;
}

// command 9 = local player spawned (1) or not (0: dead, spectating). warzone.asi
// publishes it to client mods (WZ_PLAYER_SPAWNED, e.g. the MoonLoader compass
// only draws while spawned). Login and disconnects are "not spawned" client side.
#define WZ_UI_CMD_SPAWNED   (9)

stock WzUi_SetPlayerSpawned(playerid, bool:spawned)
{
    new BitStream:bs = BS_New();
    BS_WriteValue(bs,
        PR_UINT8, WZ_UI_VERSION,
        PR_UINT8, WZ_UI_CMD_SPAWNED,
        PR_UINT8, spawned ? 1 : 0
    );
    PR_SendRPC(bs, playerid, WZ_UI_RPC);
    BS_Delete(bs);
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    WzUi_SetPlayerSpawned(playerid, true);
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    WzUi_SetPlayerSpawned(playerid, false);
    return 1;
}
