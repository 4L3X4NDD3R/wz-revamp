#include <pp-hooks>

new bool:CefReady[MAX_PLAYERS];
new bool:CefHasPlugin[MAX_PLAYERS];
new bool:CefBrowserLive[MAX_PLAYERS];
new bool:CefBrowserPending[MAX_PLAYERS];
new bool:CefUiReady[MAX_PLAYERS];
new       CefCreateCount[MAX_PLAYERS];
new       CefDestroyCount[MAX_PLAYERS];

// Deferred hide. omp-cef drops every CEF paint while a browser is hidden and keeps
// drawing its last texture, so hiding right after "<feature>:close" froze the
// closed screen in the texture and the next Show flashed it for a frame before
// the new view painted. Cef_HideBrowser now gives the input back at once, asks
// the shell for an empty transparent frame ("ui:clear", with a generation) and
// hides only after the shell says it painted ("ui:cleared") plus a short margin
// for omp-cef to upload it, or after CEF_HIDE_FALLBACK_MS. A Show in between
// cancels the pending hide.
#define CEF_HIDE_AFTER_CLEAR_MS     (80)
#define CEF_HIDE_FALLBACK_MS        (400)
new       CefHideGen[MAX_PLAYERS];
new bool:CefHidePending[MAX_PLAYERS];

forward OnCefUiReady(playerid, browserid);
forward OnCefUiCleared(playerid, browserid, const genStr[]);
forward Cef_HideNow(playerid, gen);

hook OnGameModeInit()
{
    print("[cef] adding resource ui");
    CEF_AddResource("ui");
    print("[cef] resource ui registered");
    print("[cef] require log lines: Network Server started on port 7779, ResourceManager resource ui");
    CEF_RegisterEvent("ui:ready", "OnCefUiReady");
    CEF_RegisterEvent("ui:cleared", "OnCefUiCleared", Argument_String);
    return 1;
}

hook OnGameModeExit()
{
    for (new playerid = 0; playerid < MAX_PLAYERS; playerid++)
    {
        if (!IsPlayerConnected(playerid)) continue;
        CefAuth_Close(playerid);
        CefBackpack_Hide(playerid);
        if (CefClass_IsUiActive(playerid))
            CefClass_ForceHide(playerid);
        Cef_DestroyBrowserForPlayer(playerid);
    }
    return 1;
}

hook OnPlayerConnect(playerid)
{
    CefHidePending[playerid] = false;
    CefHideGen[playerid]++;
    CefReady[playerid] = false;
    CefHasPlugin[playerid] = false;
    CefBrowserLive[playerid] = false;
    CefBrowserPending[playerid] = false;
    CefUiReady[playerid] = false;
    CefCreateCount[playerid] = 0;
    CefDestroyCount[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason

    // #region agent log
    {
        new data[160];
        format(data, sizeof data,
            "{\"playerid\":%d,\"live\":%d,\"pending\":%d,\"creates\":%d,\"destroys\":%d}",
            playerid, _:CefBrowserLive[playerid], _:CefBrowserPending[playerid],
            CefCreateCount[playerid], CefDestroyCount[playerid]);
        AgentDbg_Log("A", "cef_core.pwn:OnPlayerDisconnect", "destroy ui browser", data);
    }
    // #endregion

    Cef_DestroyBrowserForPlayer(playerid);
    return 1;
}

public OnCefInitialize(playerid, bool:success, E_CEF_INIT_REASON:reason, const message[])
{
    if (!success)
    {
        new msg[144];
        format(msg, sizeof msg, "[WZ] CEF required. Install via Warzone Launcher. (%d)", _:reason);
        SendClientMessage(playerid, COLOR_CRIMSON, msg);
        printf("[cef] init failed player %d reason %d msg %s", playerid, _:reason, message);
        SetTimerEx("KickPlayer", 5000, false, "d", playerid);
        return 0;
    }

    CefHasPlugin[playerid] = true;
    printf("[cef] init ok player %d", playerid);
    return 1;
}

// Must stay as public (not hook). omp-cef dual-calls CallPawnPublic + SAMPGDK;
// a pp-hooks callback changes the AMX signature GDK then corrupts.
public OnCefDownloadStart(playerid)
{
    printf("[cef] download start player %d", playerid);
    return 1;
}

public OnCefDownloadFinish(playerid)
{
    printf("[cef] download finish player %d", playerid);
    return 1;
}

public OnCefReady(playerid)
{
    CefReady[playerid] = true;
    printf("[cef] ready player %d", playerid);

    // Create the single UI browser early (hidden). Views open via show + events.
    Cef_EnsureBrowser(playerid);
    CefAuth_OnReady(playerid);
    return 1;
}

public OnCefBrowserCreated(playerid, browserid, bool:success, E_CEF_CREATE_STATUS:code, const reason[])
{
    if (browserid != BROWSER_UI)
        return 1;

    // #region agent log
    {
        new data[200];
        format(data, sizeof data,
            "{\"playerid\":%d,\"success\":%d,\"code\":%d,\"creates\":%d,\"pending\":%d}",
            playerid, _:success, _:code, CefCreateCount[playerid],
            _:CefBrowserPending[playerid]);
        AgentDbg_Log("E", "cef_core.pwn:OnCefBrowserCreated", "ui browser created", data);
    }
    // #endregion

    CefBrowserPending[playerid] = false;

    if (!success)
    {
        printf("[cef] browser create failed player %d code %d reason %s", playerid, _:code, reason);
        CEF_ToggleHudComponent(playerid, HUD_COMPONENT_ALL, true);
        CEF_ToggleChatInput(playerid, true);
        CefAuth_OnBrowserCreated(playerid, browserid, success, code, reason);
        return 0;
    }

    CefBrowserLive[playerid] = true;

    // UI sounds (ODI terminal, login typing): play them straight to the player.
    // Without this the browser stream is treated as world (3D) audio and is
    // never heard, since the UI browser is not attached to any object.
    CEF_SetBrowserAudioMode(playerid, BROWSER_UI, AUDIO_MODE_UI);
    CEF_SetBrowserMuted(playerid, BROWSER_UI, false);

    // First create is always pre-login. Start visible so paints feed the texture
    // immediately (hidden create + later Show = white empty surface + working input).
    printf("[cef] browser created VISIBLE player %d", playerid);
    CEF_SetBrowserVisible(playerid, BROWSER_UI, true);
    CEF_FocusBrowser(playerid, BROWSER_UI, true);
    CEF_ToggleSpawnScreen(playerid, false);
    CEF_ToggleHudComponent(playerid, HUD_COMPONENT_ALL, false);
    CEF_ToggleChatInput(playerid, false);
    TextDrawHideForPlayer(playerid, black_screen);

    CefAuth_OnBrowserCreated(playerid, browserid, success, code, reason);
    CefBackpack_OnBrowserCreated(playerid, browserid, success, code, reason);
    CefClass_OnBrowserCreated(playerid, browserid, success, code, reason);
    return 1;
}

stock bool:Cef_IsPlayerReady(playerid)
{
    return CefReady[playerid] && CefHasPlugin[playerid];
}

stock bool:Cef_IsBrowserLive(playerid)
{
    return CefBrowserLive[playerid];
}

stock bool:Cef_IsUiReady(playerid)
{
    return CefUiReady[playerid];
}

public OnCefUiCleared(playerid, browserid, const genStr[])
{
    #pragma unused browserid
    new gen = strval(genStr);
    if (CefHidePending[playerid] && gen == CefHideGen[playerid])
        SetTimerEx("Cef_HideNow", CEF_HIDE_AFTER_CLEAR_MS, false, "ii", playerid, gen);
    return 1;
}

public Cef_HideNow(playerid, gen)
{
    if (!IsPlayerConnected(playerid) || !CefHidePending[playerid] || gen != CefHideGen[playerid])
        return 0;
    CefHidePending[playerid] = false;
    // The WZ chat (chat_cef.pwn) draws on this browser: keep it up, transparent.
    if (CefBrowserLive[playerid] && !WzChat_IsOn(playerid))
        CEF_SetBrowserVisible(playerid, BROWSER_UI, false);
    return 1;
}

public OnCefUiReady(playerid, browserid)
{
    #pragma unused browserid

    CefUiReady[playerid] = true;
    printf("[cef] ui ready player %d", playerid);

    // #region agent log
    {
        new data[80];
        format(data, sizeof data, "{\"playerid\":%d}", playerid);
        AgentDbg_Log("A", "cef_core.pwn:OnCefUiReady", "shell ui ready", data);
    }
    // #endregion

    // After ReloadBrowser the shell boots again; keep auth overlay up and re-init.
    if (CefAuth_IsPending(playerid))
    {
        Cef_ShowBrowser(playerid, true);
        printf("[cef] ui ready re-show auth player %d", playerid);
    }

    CefAuth_TryOpenWhenReady(playerid);
    WzChat_OnUiReady(playerid);
    WzHud_OnUiReady(playerid);
    return 1;
}

stock Cef_EnsureBrowser(playerid)
{
    if (!Cef_IsPlayerReady(playerid))
        return 0;

    if (CefBrowserLive[playerid] || CefBrowserPending[playerid])
        return 1;

    // #region agent log
    {
        new data[120];
        format(data, sizeof data,
            "{\"playerid\":%d,\"creates\":%d}",
            playerid, CefCreateCount[playerid] + 1);
        AgentDbg_Log("A", "cef_core.pwn:Cef_EnsureBrowser", "create browser ui", data);
    }
    // #endregion

    CefBrowserPending[playerid] = true;
    CefCreateCount[playerid]++;

#if defined CEF_AUTH_DEV
    printf("[cef] create ui browser player %d url %s", playerid, CEF_UI_DEV_URL);
    CEF_CreateBrowser(playerid, BROWSER_UI, CEF_UI_DEV_URL, false, true);
#else
    printf("[cef] create ui browser player %d url %s", playerid, CEF_UI_URL);
    CEF_CreateBrowser(playerid, BROWSER_UI, CEF_UI_URL, false, true);
#endif
    return 1;
}

stock Cef_ShowBrowser(playerid, bool:overlay_auth)
{
    if (!CefBrowserLive[playerid])
        return 0;

    // #region agent log
    {
        new data[100];
        format(data, sizeof data,
            "{\"playerid\":%d,\"overlayAuth\":%d,\"creates\":%d}",
            playerid, _:overlay_auth, CefCreateCount[playerid]);
        AgentDbg_Log("A", "cef_core.pwn:Cef_ShowBrowser", "show browser ui", data);
    }
    // #endregion

    if (overlay_auth)
    {
        // Do NOT put a TextDraw over auth. If TDs composite above CEF, any cover
        // (even "black") can hide the login while input still works. Auth React
        // already paints opaque; spawn screen toggle covers native class UI.
        TextDrawHideForPlayer(playerid, black_screen);
        CEF_ToggleSpawnScreen(playerid, false);
        CEF_ToggleHudComponent(playerid, HUD_COMPONENT_ALL, false);
        printf("[cef] show auth overlay player %d (no black_screen td)", playerid);
    }

    // A hide still waiting for its clear frame must not hide this new view.
    if (CefHidePending[playerid])
    {
        CefHidePending[playerid] = false;
        CefHideGen[playerid]++;
    }

    CEF_ToggleChatInput(playerid, false);
    CEF_SetBrowserVisible(playerid, BROWSER_UI, true);
    CEF_FocusBrowser(playerid, BROWSER_UI, true);
    return 1;
}

stock Cef_ResetUiReady(playerid)
{
    CefUiReady[playerid] = false;
    return 1;
}

stock Cef_HideBrowser(playerid, bool:restore_hud)
{
    // #region agent log
    {
        new data[100];
        format(data, sizeof data,
            "{\"playerid\":%d,\"restoreHud\":%d,\"live\":%d}",
            playerid, _:restore_hud, _:CefBrowserLive[playerid]);
        AgentDbg_Log("A", "cef_core.pwn:Cef_HideBrowser", "hide browser ui", data);
    }
    // #endregion

    if (CefBrowserLive[playerid])
    {
        // Input back now; the (transparent) browser goes away once it painted an
        // empty frame, see CefHidePending.
        CEF_FocusBrowser(playerid, BROWSER_UI, false);
        new gen = ++CefHideGen[playerid];
        CefHidePending[playerid] = true;
        new genStr[12];
        valstr(genStr, gen);
        CEF_EmitEvent(playerid, BROWSER_UI, "ui:clear", CEF_STR(genStr));
        SetTimerEx("Cef_HideNow", CEF_HIDE_FALLBACK_MS, false, "ii", playerid, gen);
    }

    CEF_ToggleChatInput(playerid, true);

    if (restore_hud)
    {
        CEF_ToggleHudComponent(playerid, HUD_COMPONENT_ALL, true);
        TextDrawHideForPlayer(playerid, black_screen);
    }

    return 1;
}

stock Cef_DestroyBrowserForPlayer(playerid)
{
    if (!CefBrowserLive[playerid] && !CefBrowserPending[playerid])
        return 0;

    // #region agent log
    {
        new data[120];
        format(data, sizeof data,
            "{\"playerid\":%d,\"creates\":%d,\"destroys\":%d}",
            playerid, CefCreateCount[playerid], CefDestroyCount[playerid] + 1);
        AgentDbg_Log("A", "cef_core.pwn:Cef_DestroyBrowserForPlayer", "destroy browser ui", data);
    }
    // #endregion

    CEF_DestroyBrowser(playerid, BROWSER_UI);
    CefBrowserLive[playerid] = false;
    CefBrowserPending[playerid] = false;
    CefUiReady[playerid] = false;
    CefDestroyCount[playerid]++;
    return 1;
}
