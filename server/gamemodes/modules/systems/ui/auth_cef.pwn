#include <pp-hooks>

new E_AUTH_MODE:AuthMode[MAX_PLAYERS];
new bool:AuthPending[MAX_PLAYERS];
new bool:ClientD3dReady[MAX_PLAYERS];
new bool:ClassSelectReached[MAX_PLAYERS];
new bool:AuthOverlayShown[MAX_PLAYERS];
new CefD3dFallbackTimer[MAX_PLAYERS];
new CefOpenDelayTimer[MAX_PLAYERS];
new CefSpawnScreenTimer[MAX_PLAYERS];

#define CEF_D3D_FALLBACK_MS           (8000)
#define CEF_LOCALHOST_D3D_FALLBACK_MS (2000)
#define CEF_D3D_OPEN_DELAY_MS         (1500)
// Native class UI redraws itself on RequestClass / F4 and sits ABOVE CEF
// (TAB scoreboard reveals the login underneath). Keep hammering it off.
#define CEF_SPAWN_SCREEN_KEEPALIVE_MS (250)

stock CefAuth_SignalD3dReady(playerid)
{
    if (ClientD3dReady[playerid])
        return 0;

    if (CefD3dFallbackTimer[playerid] != 0)
    {
        KillTimer(CefD3dFallbackTimer[playerid]);
        CefD3dFallbackTimer[playerid] = 0;
    }

    ClientD3dReady[playerid] = true;

    printf("[cef-auth] d3d ready player %d (open in %dms)", playerid, CEF_D3D_OPEN_DELAY_MS);

    if (CefOpenDelayTimer[playerid] != 0)
        KillTimer(CefOpenDelayTimer[playerid]);

    CefOpenDelayTimer[playerid] = SetTimerEx("CefAuth_OpenDelayed", CEF_D3D_OPEN_DELAY_MS, false, "i", playerid);
    return 1;
}

forward Auth_SubmitRegisterPassword(playerid, const password[]);
forward Auth_SubmitLoginPassword(playerid, const password[]);
forward OnCefAuthSubmit(playerid, browserid, const password[]);
forward OnCefAuthCancel(playerid, browserid);
forward OnCefAuthReady(playerid, browserid);
forward CefAuth_OnClientD3DReady(playerid);
forward CefAuth_D3dFallback(playerid);
forward CefAuth_OpenDelayed(playerid);
forward CefAuth_WarnIfNotReady(playerid);
forward CefAuth_OnReady(playerid);

// The white "login" plate is NOT a second CEF browser. TAB reveals the real
// PasswordGate underneath: SA-MP's native class-selection UI draws above CEF
// and keeps reappearing on RequestClass. Hide it and keep it hidden.
stock CefAuth_SuppressNativeClassUi(playerid)
{
    if (!IsPlayerConnected(playerid) || Player[playerid][Logged])
        return 0;

    CEF_ToggleSpawnScreen(playerid, false);
    CEF_ToggleHudComponent(playerid, HUD_COMPONENT_ALL, false);
    CEF_ToggleChatInput(playerid, false);
    return 1;
}

forward CefAuth_SpawnScreenKeepAlive(playerid);
public CefAuth_SpawnScreenKeepAlive(playerid)
{
    if (!IsPlayerConnected(playerid) || !AuthPending[playerid] || Player[playerid][Logged])
    {
        CefSpawnScreenTimer[playerid] = 0;
        return 0;
    }

    CefAuth_SuppressNativeClassUi(playerid);
    return 1;
}

stock CefAuth_StartSpawnScreenKeepAlive(playerid)
{
    if (CefSpawnScreenTimer[playerid] != 0)
        return 0;

    CefAuth_SuppressNativeClassUi(playerid);
    CefSpawnScreenTimer[playerid] = SetTimerEx(
        "CefAuth_SpawnScreenKeepAlive",
        CEF_SPAWN_SCREEN_KEEPALIVE_MS,
        true,
        "i",
        playerid
    );
    printf("[cef-auth] spawn-screen keepalive ON player %d", playerid);
    return 1;
}

stock CefAuth_StopSpawnScreenKeepAlive(playerid)
{
    if (CefSpawnScreenTimer[playerid] == 0)
        return 0;

    KillTimer(CefSpawnScreenTimer[playerid]);
    CefSpawnScreenTimer[playerid] = 0;
    printf("[cef-auth] spawn-screen keepalive OFF player %d", playerid);
    return 1;
}

stock CefAuth_HoldNativeClassUi(playerid)
{
    if (Player[playerid][Logged])
        return 0;

    if (!ClassSelectReached[playerid])
        return 0;

    TogglePlayerSpectating(playerid, true);
    TextDrawHideForPlayer(playerid, black_screen);

    if (Cef_IsPlayerReady(playerid))
    {
        CefAuth_SuppressNativeClassUi(playerid);
        CefAuth_StartSpawnScreenKeepAlive(playerid);
    }

    printf("[cef-auth] hold native ui player %d spectate=1 spawn_screen=off", playerid);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    AuthMode[playerid] = AUTH_MODE_NONE;
    AuthPending[playerid] = false;
    ClientD3dReady[playerid] = false;
    ClassSelectReached[playerid] = false;
    AuthOverlayShown[playerid] = false;
    CefD3dFallbackTimer[playerid] = 0;
    CefOpenDelayTimer[playerid] = 0;
    CefSpawnScreenTimer[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason

    // #region agent log
    {
        new data[120];
        format(data, sizeof data,
            "{\"playerid\":%d,\"authPending\":%d,\"logged\":%d,\"browserLive\":%d}",
            playerid, _:AuthPending[playerid], _:Player[playerid][Logged],
            _:Cef_IsBrowserLive(playerid));
        AgentDbg_Log("D", "auth_cef.pwn:OnPlayerDisconnect", "auth disconnect cleanup", data);
    }
    // #endregion

    if (CefD3dFallbackTimer[playerid] != 0)
    {
        KillTimer(CefD3dFallbackTimer[playerid]);
        CefD3dFallbackTimer[playerid] = 0;
    }
    if (CefOpenDelayTimer[playerid] != 0)
    {
        KillTimer(CefOpenDelayTimer[playerid]);
        CefOpenDelayTimer[playerid] = 0;
    }
    CefAuth_StopSpawnScreenKeepAlive(playerid);

    AuthPending[playerid] = false;
    AuthMode[playerid] = AUTH_MODE_NONE;
    AuthOverlayShown[playerid] = false;
    // Browser destroy is handled once in cef_core OnPlayerDisconnect.
    return 1;
}

hook OnGameModeInit()
{
    CEF_RegisterEvent("auth:submit", "OnCefAuthSubmit", Argument_String);
    CEF_RegisterEvent("auth:cancel", "OnCefAuthCancel");
    CEF_RegisterEvent("auth:ready", "OnCefAuthReady");
    return 1;
}

stock CefAuth_SendInit(playerid)
{
    if (!Cef_IsBrowserLive(playerid) || !AuthPending[playerid])
        return 0;

    new playerName[MAX_PLAYER_NAME];
    GetPlayerName(playerid, playerName, sizeof playerName);

    new modeStr[16];
    if (AuthMode[playerid] == AUTH_MODE_REGISTER)
        format(modeStr, sizeof modeStr, "register");
    else
        format(modeStr, sizeof modeStr, "login");

    new clientState = WzAuth_ClientState(playerid);

    // mode|name|online|max|season|client (1 ok, 2 verifying, 0 blocked). The login terminal prints these;
    // the first two fields are all older UIs read.
    new online;
    foreach (new i : Player)
        online++;

    new season[64];
    Season_GetName(season, sizeof season);
    for (new c; season[c] != EOS; c++)
        if (season[c] == '|') season[c] = '/';

    new initPayload[192];
    format(initPayload, sizeof initPayload, "%s|%s|%d|%d|%s|%d",
        modeStr, playerName, online, GetMaxPlayers(), season, clientState);

    // 2 = still waiting for the launcher handshake (terminal shows "verifying"
    // and gets re-sent), 0 = no handshake in time: "access blocked", no password
    // prompt, kick a few seconds later.
    if (clientState == 2)
        WzAuth_OnPendingScreen(playerid);
    else if (clientState == 0)
        WzAuth_OnBlockedScreen(playerid);
    CEF_EmitEvent(playerid, BROWSER_UI, "auth:init", CEF_STR(initPayload));
    return 1;
}

stock CefAuth_SetMode(playerid, E_AUTH_MODE:mode)
{
    AuthMode[playerid] = mode;
    AuthPending[playerid] = true;
    CefAuth_TryOpenWhenReady(playerid);
    SetTimerEx("CefAuth_WarnIfNotReady", 12000, false, "i", playerid);
}

stock bool:CefAuth_IsPending(playerid)
{
    return AuthPending[playerid];
}

stock CefAuth_ScheduleD3dFallback(playerid)
{
    if (CefD3dFallbackTimer[playerid] != 0)
        KillTimer(CefD3dFallbackTimer[playerid]);

    new fallbackMs = CEF_D3D_FALLBACK_MS;
    if (IsPlayerLocalNetwork(playerid))
        fallbackMs = CEF_LOCALHOST_D3D_FALLBACK_MS;

    CefD3dFallbackTimer[playerid] = SetTimerEx("CefAuth_D3dFallback", fallbackMs, false, "i", playerid);
}

stock CefAuth_TryOpenWhenReady(playerid)
{
    if (!AuthPending[playerid] || Player[playerid][Logged])
        return 0;

    if (!ClassSelectReached[playerid])
    {
        printf("[cef-auth] wait class select player %d", playerid);
        return 0;
    }

    if (!Cef_IsPlayerReady(playerid))
    {
        printf("[cef-auth] wait handshake player %d", playerid);
        return 0;
    }

    if (!ClientD3dReady[playerid])
    {
        printf("[cef-auth] wait d3d player %d", playerid);
        return 0;
    }

    // Pre-pp gate: shell must be up so auth:init can mount PasswordGate.
    if (!Cef_IsUiReady(playerid))
    {
        printf("[cef-auth] wait ui ready player %d", playerid);
        return 0;
    }

    return CefAuth_TryOpen(playerid);
}

// Entry point for class select. Called from the hook and from gm.pwn.
stock CefAuth_OnClassSelect(playerid)
{
    if (Player[playerid][Logged])
        return 0;

    if (!ClassSelectReached[playerid])
    {
        ClassSelectReached[playerid] = true;
        printf("[cef-auth] class select reached player %d", playerid);
    }

    CefAuth_HoldNativeClassUi(playerid);
    CefAuth_TryOpenWhenReady(playerid);
    return 1;
}

hook OnPlayerRequestClass(playerid, classid)
{
    #pragma unused classid
    CefAuth_OnClassSelect(playerid);
    return 1;
}

stock CefAuth_TryOpen(playerid)
{
    if (!AuthPending[playerid] || Player[playerid][Logged])
        return 0;

    if (!Cef_IsPlayerReady(playerid) || !Cef_IsUiReady(playerid))
        return 0;

    // #region agent log
    {
        new data[120];
        format(data, sizeof data,
            "{\"playerid\":%d,\"mode\":%d,\"live\":%d,\"uiReady\":%d}",
            playerid, _:AuthMode[playerid], _:Cef_IsBrowserLive(playerid),
            _:Cef_IsUiReady(playerid));
        AgentDbg_Log("D", "auth_cef.pwn:CefAuth_TryOpen", "prepare auth view", data);
    }
    // #endregion

    CefAuth_HoldNativeClassUi(playerid);
    CEF_ToggleHudComponent(playerid, HUD_COMPONENT_ALL, false);
    CEF_ToggleChatInput(playerid, false);
    Cef_EnsureBrowser(playerid);

    if (!Cef_IsBrowserLive(playerid))
    {
        printf("[cef-auth] wait browser player %d", playerid);
        return 0;
    }

    if (AuthOverlayShown[playerid])
    {
        CefAuth_SendInit(playerid);
        CefAuth_StartSpawnScreenKeepAlive(playerid);
        return 1;
    }

    AuthOverlayShown[playerid] = true;
    Cef_ShowBrowser(playerid, true);
    CefAuth_SendInit(playerid);
    CefAuth_StartSpawnScreenKeepAlive(playerid);
    printf("[cef-auth] overlay shown + auth init player %d", playerid);
    return 1;
}

stock CefAuth_Close(playerid)
{
    AuthPending[playerid] = false;
    AuthMode[playerid] = AUTH_MODE_NONE;
    AuthOverlayShown[playerid] = false;
    CefAuth_StopSpawnScreenKeepAlive(playerid);

    // #region agent log
    {
        new data[80];
        format(data, sizeof data,
            "{\"playerid\":%d,\"live\":%d}",
            playerid, _:Cef_IsBrowserLive(playerid));
        AgentDbg_Log("D", "auth_cef.pwn:CefAuth_Close", "hide auth view", data);
    }
    // #endregion

    if (Cef_IsBrowserLive(playerid))
    {
        // Switch shell to solid blank WHILE STILL VISIBLE so the client texture
        // is overwritten (login pixels). Hiding first freezes the login frame and
        // the next Show (class) flashes it for one frame.
        CEF_EmitEvent(playerid, BROWSER_UI, "auth:close");
        CEF_SetBrowserVisible(playerid, BROWSER_UI, true);
        CEF_FocusBrowser(playerid, BROWSER_UI, false);
        TextDrawHideForPlayer(playerid, black_screen);
        // LoginTerminal shows "acceso concedido" + power-off (~700ms) before the
        // blank frame; leave time for both and for class select to take over.
        SetTimerEx("CefAuth_HideAfterBlank", 1500, false, "i", playerid);
        return;
    }

    Cef_HideBrowser(playerid, true);
}

forward CefAuth_HideAfterBlank(playerid);
public CefAuth_HideAfterBlank(playerid)
{
    if (!IsPlayerConnected(playerid))
        return 0;

    if (!Player[playerid][Logged])
        return 0;

    // Another focused UI owns the overlay now - leave it alone.
    if (CefBackpack_IsUiActive(playerid) || CefClass_IsUiActive(playerid))
        return 0;

    Cef_HideBrowser(playerid, true);
    return 1;
}

stock CefAuth_ShowError(playerid, const message[], attemptsLeft = -1)
{
    if (!Cef_IsBrowserLive(playerid))
        return;

    if (attemptsLeft >= 0)
    {
        new payload[96];
        format(payload, sizeof payload, "%s|%d", message, attemptsLeft);
        CEF_EmitEvent(playerid, BROWSER_UI, "auth:error", CEF_STR(payload));
    }
    else
    {
        CEF_EmitEvent(playerid, BROWSER_UI, "auth:error", CEF_STR(message));
    }
}

public CefAuth_WarnIfNotReady(playerid)
{
    if (!IsPlayerConnected(playerid) || Player[playerid][Logged])
        return 1;

    if (Cef_IsPlayerReady(playerid))
        return 1;

    printf("[cef-auth] handshake timeout player %d native=%d (need udp 7779)", playerid, _:CEF_PlayerHasPlugin(playerid));
    SendClientMessage(playerid, COLOR_CRIMSON, "[WZ] CEF handshake timeout. Server log must show: Network Server started on port 7779.");
    return 1;
}

public CefAuth_OnReady(playerid)
{
    CefAuth_ScheduleD3dFallback(playerid);
    CefAuth_TryOpenWhenReady(playerid);
    return 1;
}

public CefAuth_OnClientD3DReady(playerid)
{
    CefAuth_SignalD3dReady(playerid);
    return 1;
}

public CefAuth_OpenDelayed(playerid)
{
    CefOpenDelayTimer[playerid] = 0;

    if (!IsPlayerConnected(playerid))
        return 1;

    if (Player[playerid][Logged])
        return 1;

    CefAuth_TryOpenWhenReady(playerid);
    return 1;
}

public CefAuth_D3dFallback(playerid)
{
    CefD3dFallbackTimer[playerid] = 0;

    if (!IsPlayerConnected(playerid) || ClientD3dReady[playerid])
        return 1;

    if (Player[playerid][Logged])
        return 1;

    printf("[cef-auth] d3d fallback player %d", playerid);
    CefAuth_SignalD3dReady(playerid);
    return 1;
}

public CefAuth_OnBrowserCreated(playerid, browserid, bool:success, E_CEF_CREATE_STATUS:code, const reason[])
{
    #pragma unused browserid, code, reason

    if (!success)
    {
        if (AuthPending[playerid] && !Player[playerid][Logged])
        {
            SendClientMessage(playerid, COLOR_CRIMSON, "[WZ] Failed to open auth UI.");
            Kick(playerid);
        }
        return 0;
    }

    // Browser is live; open auth only when D3D + shell ui:ready are also set.
    if (AuthPending[playerid] && !Player[playerid][Logged])
        CefAuth_TryOpenWhenReady(playerid);

    return 1;
}

public OnCefAuthReady(playerid, browserid)
{
    #pragma unused browserid
    printf("[cef-auth] webview ready player %d", playerid);

    if (!AuthPending[playerid] || Player[playerid][Logged])
        return 1;

    if (!ClassSelectReached[playerid])
        return 1;

    // PasswordGate mounted; keep overlay up and refresh payload.
    Cef_ShowBrowser(playerid, true);
    CefAuth_SendInit(playerid);
    return 1;
}

public OnCefAuthSubmit(playerid, browserid, const password[])
{
    #pragma unused browserid

    if (Player[playerid][Logged] || !AuthPending[playerid])
        return 0;

    // No login or account creation before the launcher handshake: a client
    // without warzone.asi could otherwise register and spawn during the grace
    // period before WZ_AuthTimeout kicks it. Legit clients are verified ~1.5s
    // after connecting, before this screen even opens.
    if (!WzAuth_IsVerified(playerid))
    {
        CefAuth_ShowError(playerid, "Cliente no verificado. Entra con el Warzone Launcher");
        return 0;
    }

    if (AuthMode[playerid] == AUTH_MODE_REGISTER)
        Auth_SubmitRegisterPassword(playerid, password);
    else
        Auth_SubmitLoginPassword(playerid, password);

    return 1;
}

public OnCefAuthCancel(playerid, browserid)
{
    #pragma unused browserid

    CefAuth_Close(playerid);
    CEF_ExitGame(playerid);
    return 1;
}
