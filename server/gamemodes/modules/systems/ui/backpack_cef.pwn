#include <pp-hooks>

// Backpack CEF (Y or /m).
//
// Why it is built this way: while the UI browser has focus, every key event
// goes to the CEF instead of the game. If focus changes while a key is down,
// the game sees the press but never the release (or the other way round) and
// keeps that key "held": Y kept reopening the backpack while the player walked
// and W/A/S/D made the player walk alone after using an item. So:
//   * Focus (mouse pointer + CEF keyboard) is only taken once the player holds
//     no game key at all (checked from sync in OnPlayerUpdate). The player is
//     frozen at that same moment, not before.
//   * The CEF acts on key *release* (close / use), so the whole key press stays
//     inside the CEF and nothing is pending when focus goes back to the game.
//   * Using an item drops focus at once and leaves only the banner, which never
//     takes focus; nothing on screen can reopen the backpack.

enum
{
    BP_CLOSED = 0,
    BP_OPEN,    // cards on screen (focused once keys are released)
    BP_BANNER   // item used: bottom banner only, no focus
}

new       BackpackState[MAX_PLAYERS];
new bool:BackpackShown[MAX_PLAYERS];
new bool:BackpackFocused[MAX_PLAYERS];
new       BackpackBannerTimer[MAX_PLAYERS];
new       BackpackShowTimer[MAX_PLAYERS];
new       BackpackKeyMs[MAX_PLAYERS];

#define BACKPACK_SHOW_DELAY_MS   (200)
// Y is ignored this long after any open/close so a bounce does not reopen it.
#define BACKPACK_KEY_DEBOUNCE_MS (600)

hook OnGameModeInit()
{
    CEF_RegisterEvent("backpack:ready", "OnCefBackpackReady");
    CEF_RegisterEvent("backpack:use",   "OnCefBackpackUse", Argument_String);
    CEF_RegisterEvent("backpack:close", "OnCefBackpackClose");
    return 1;
}

stock CefBackpack_Reset(playerid)
{
    if (BackpackBannerTimer[playerid] != 0)
    {
        KillTimer(BackpackBannerTimer[playerid]);
        BackpackBannerTimer[playerid] = 0;
    }

    if (BackpackShowTimer[playerid] != 0)
    {
        KillTimer(BackpackShowTimer[playerid]);
        BackpackShowTimer[playerid] = 0;
    }

    BackpackState[playerid]   = BP_CLOSED;
    BackpackShown[playerid]   = false;
    BackpackFocused[playerid] = false;
}

hook OnPlayerConnect(playerid)
{
    CefBackpack_Reset(playerid);
    BackpackKeyMs[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    // UI browser destroy is centralized in cef_core.
    CefBackpack_Reset(playerid);
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    #pragma unused killerid
    #pragma unused reason

    if (BackpackState[playerid] != BP_CLOSED)
        CefBackpack_Hide(playerid);

    return 1;
}

CMD:m(playerid, params[])
{
    #pragma unused params
    CefBackpack_Toggle(playerid);
    return 1;
}

CMD:mochila(playerid, params[])
{
    #pragma unused params
    CefBackpack_Toggle(playerid);
    return 1;
}

hook OnPlayerKeyStateChange(playerid, KEY:newkeys, KEY:oldkeys)
{
    // These only reach the server while the CEF is NOT focused (cards waiting
    // for keys to be released, banner, or closed). While focused, the CEF
    // handles Y / N / Esc itself.

    // Y acts on release so the game sees the full press before any focus.
    if ((oldkeys & KEY_YES) && !(newkeys & KEY_YES) && !IsPlayerAiming(playerid) && !IsPlayerInAnyVehicle(playerid))
    {
        CefBackpack_Toggle(playerid);
        return 1;
    }

    if ((newkeys & KEY_NO) && !(oldkeys & KEY_NO) && !IsPlayerAiming(playerid) && !IsPlayerInAnyVehicle(playerid))
    {
        // UI or banner on screen: N closes. Otherwise: legacy plate hotkey.
        if (BackpackState[playerid] != BP_CLOSED)
        {
            CefBackpack_Hide(playerid);
            return 1;
        }

        Backpack_UsePlates(playerid);
        return 1;
    }

    return 1;
}

hook OnPlayerUpdate(playerid)
{
    if (BackpackState[playerid] != BP_OPEN || !BackpackShown[playerid] || BackpackFocused[playerid])
        return 1;

    new KEY:keys, ud, lr;
    GetPlayerKeys(playerid, keys, ud, lr);
    if (keys == KEY:0 && ud == 0 && lr == 0)
        CefBackpack_TakeFocus(playerid);

    return 1;
}

stock CefBackpack_Toggle(playerid)
{
    if (!Cef_IsPlayerReady(playerid))
    {
        SendWZMessage(playerid, COLOR_CRIMSON, "CEF no disponible. Usa el Warzone Launcher.");
        return 0;
    }

    new now = GetTickCount();
    if (now - BackpackKeyMs[playerid] < BACKPACK_KEY_DEBOUNCE_MS)
        return 0;
    BackpackKeyMs[playerid] = now;

    if (BackpackState[playerid] != BP_CLOSED)
        return CefBackpack_Hide(playerid);

    return CefBackpack_Open(playerid);
}

stock CefBackpack_Open(playerid)
{
    if (BackpackState[playerid] != BP_CLOSED)
        return 0;

    if (CefClass_IsUiActive(playerid))
        return 0;

    if (IsPlayerInAnyVehicle(playerid))
        return 0;

    BackpackState[playerid]   = BP_OPEN;
    BackpackShown[playerid]   = false;
    BackpackFocused[playerid] = false;
    Cef_EnsureBrowser(playerid);
    PlayerPlaySound(playerid, 1039, 0.0, 0.0, 0.0);

    if (!Cef_IsBrowserLive(playerid))
    {
        if (BackpackShowTimer[playerid] != 0)
            KillTimer(BackpackShowTimer[playerid]);
        BackpackShowTimer[playerid] = SetTimerEx("CefBackpack_ShowDeferred", BACKPACK_SHOW_DELAY_MS, false, "i", playerid);
        return 1;
    }

    CefBackpack_Show(playerid);
    return 1;
}

// Paint the cards without focus. Focus comes in OnPlayerUpdate.
stock CefBackpack_Show(playerid)
{
    if (BackpackState[playerid] != BP_OPEN || BackpackShown[playerid] || !Cef_IsBrowserLive(playerid))
        return 0;

    if (BackpackShowTimer[playerid] != 0)
    {
        KillTimer(BackpackShowTimer[playerid]);
        BackpackShowTimer[playerid] = 0;
    }

    BackpackShown[playerid] = true;
    CEF_ToggleChatInput(playerid, false);
    CEF_SetBrowserVisible(playerid, BROWSER_UI, true);
    CefBackpack_SendState(playerid);
    return 1;
}

stock CefBackpack_TakeFocus(playerid)
{
    if (BackpackFocused[playerid])
        return 0;

    BackpackFocused[playerid] = true;
    TogglePlayerControllable(playerid, 0);
    CEF_FocusBrowser(playerid, BROWSER_UI, true);
    CEF_EmitEvent(playerid, BROWSER_UI, "backpack:focus");
    return 1;
}

stock bool:CefBackpack_IsUiActive(playerid)
{
    return BackpackState[playerid] != BP_CLOSED;
}

stock CefBackpack_Close(playerid)
{
    if (BackpackState[playerid] == BP_CLOSED)
        return 0;

    return CefBackpack_Hide(playerid);
}

stock CefBackpack_Hide(playerid)
{
    new bool:wasActive = BackpackState[playerid] != BP_CLOSED;

    CefBackpack_Reset(playerid);
    BackpackKeyMs[playerid] = GetTickCount();

    if (!wasActive)
        return 1;

    if (Cef_IsBrowserLive(playerid))
        CEF_EmitEvent(playerid, BROWSER_UI, "backpack:close");

    Cef_HideBrowser(playerid, false);

    // The medkit restores control itself when its animation ends.
    if (!Backpack_IsMedkitBusy(playerid))
        TogglePlayerControllable(playerid, 1);

    return 1;
}

// Compat for older call sites.
stock CefBackpack_ForceClose(playerid)
{
    return CefBackpack_Hide(playerid);
}

stock CefBackpack_SendState(playerid)
{
    if (!Cef_IsBrowserLive(playerid))
        return;

    new payload[32];
    format(payload, sizeof payload, "%d|%d|%d",
        Backpack[playerid][Medkit],
        Backpack[playerid][Ammo],
        Backpack[playerid][Plates]);

    CEF_EmitEvent(playerid, BROWSER_UI, "backpack:init", CEF_STR(payload));
}

public CefBackpack_OnBrowserCreated(playerid, browserid, bool:success, E_CEF_CREATE_STATUS:code, const reason[])
{
    #pragma unused browserid, code, reason

    if (!success)
    {
        if (BackpackState[playerid] != BP_CLOSED)
            CefBackpack_Hide(playerid);
        return 0;
    }

    CefBackpack_Show(playerid);
    return 1;
}

forward CefBackpack_ShowDeferred(playerid);
public CefBackpack_ShowDeferred(playerid)
{
    BackpackShowTimer[playerid] = 0;

    if (IsPlayerConnected(playerid))
        CefBackpack_Show(playerid);

    return 1;
}

forward OnCefBackpackReady(playerid, browserid);
public OnCefBackpackReady(playerid, browserid)
{
    #pragma unused browserid
    CefBackpack_Show(playerid);
    return 1;
}

// Item used: drop focus now, unfreeze (except medkit) and show only the banner.
stock CefBackpack_BeginBanner(playerid, const banner[], durationMs)
{
    BackpackState[playerid]   = BP_BANNER;
    BackpackFocused[playerid] = false;

    if (Cef_IsBrowserLive(playerid))
    {
        CEF_FocusBrowser(playerid, BROWSER_UI, false);
        CEF_EmitEvent(playerid, BROWSER_UI, "backpack:banner", CEF_STR(banner));
    }

    CEF_ToggleChatInput(playerid, true);

    if (!Backpack_IsMedkitBusy(playerid))
        TogglePlayerControllable(playerid, 1);

    if (BackpackBannerTimer[playerid] != 0)
        KillTimer(BackpackBannerTimer[playerid]);
    BackpackBannerTimer[playerid] = SetTimerEx("CefBackpack_BannerDone", durationMs, false, "i", playerid);
}

forward OnCefBackpackUse(playerid, browserid, const item[]);
public OnCefBackpackUse(playerid, browserid, const item[])
{
    #pragma unused browserid

    if (BackpackState[playerid] != BP_OPEN)
        return 0;

    // The view hides its cards as soon as it sends a use, so every path here
    // must end in the banner or in a full close. A failed use (empty, weapons
    // already full, already plating) closes: the chat message says why.
    if (!strcmp(item, "medkit", true) && Backpack_UseMedkit(playerid))
        CefBackpack_BeginBanner(playerid, "medkit|3000", 3400);
    else if (!strcmp(item, "ammo", true) && Backpack_UseAmmo(playerid))
        CefBackpack_BeginBanner(playerid, "ammo|1400", 1700);
    else if (!strcmp(item, "plates", true) && Backpack_UsePlates(playerid))
        CefBackpack_BeginBanner(playerid, "plates|1500", 1900);
    else
        CefBackpack_Hide(playerid);

    return 1;
}

forward CefBackpack_BannerDone(playerid);
public CefBackpack_BannerDone(playerid)
{
    BackpackBannerTimer[playerid] = 0;

    if (IsPlayerConnected(playerid) && BackpackState[playerid] == BP_BANNER)
        CefBackpack_Hide(playerid);

    return 1;
}

forward OnCefBackpackClose(playerid, browserid);
public OnCefBackpackClose(playerid, browserid)
{
    #pragma unused browserid
    CefBackpack_Hide(playerid);
    return 1;
}
