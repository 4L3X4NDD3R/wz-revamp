#include <pp-hooks>

#define TOPS_SHOW_DELAY_MS (200)

new bool:TopsUiOpen[MAX_PLAYERS];
new bool:TopsUiShown[MAX_PLAYERS];
new TopsShowTimer[MAX_PLAYERS];

forward CefTops_Open(playerid);
forward CefTops_Hide(playerid);
forward CefTops_ShowDeferred(playerid);

hook OnGameModeInit()
{
    CEF_RegisterEvent("tops:ready", "OnCefTopsReady");
    CEF_RegisterEvent("tops:close", "OnCefTopsClose");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    TopsUiOpen[playerid] = false;
    TopsUiShown[playerid] = false;
    TopsShowTimer[playerid] = -1;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    if (TopsShowTimer[playerid] != -1)
    {
        KillTimer(TopsShowTimer[playerid]);
        TopsShowTimer[playerid] = -1;
    }
    TopsUiOpen[playerid] = false;
    TopsUiShown[playerid] = false;
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    #pragma unused killerid
    #pragma unused reason

    if (TopsUiOpen[playerid])
        CefTops_Hide(playerid);
    return 1;
}

stock bool:CefTops_IsUiActive(playerid)
{
    return TopsUiOpen[playerid];
}

stock CefTops_CancelShowTimer(playerid)
{
    if (TopsShowTimer[playerid] != -1)
    {
        KillTimer(TopsShowTimer[playerid]);
        TopsShowTimer[playerid] = -1;
    }
}

stock CefTops_SendState(playerid)
{
    if (!Cef_IsBrowserLive(playerid))
        return 0;

    static payload[2560];
    payload[0] = '\0';
    BuildTopsPayload(payload, sizeof payload);
    CEF_EmitEvent(playerid, BROWSER_UI, "tops:init", CEF_STR(payload));
    return 1;
}

stock CefTops_ShowNow(playerid)
{
    if (!TopsUiOpen[playerid] || TopsUiShown[playerid])
        return 0;

    CefTops_CancelShowTimer(playerid);
    TopsUiShown[playerid] = true;

    Cef_ShowBrowser(playerid, false);
    CEF_ToggleHudComponent(playerid, HUD_COMPONENT_ALL, false);
    return 1;
}

stock CefTops_Open(playerid)
{
    if (!Player[playerid][Logged])
        return 0;

    if (TopsUiOpen[playerid])
    {
        CefTops_SendState(playerid);
        return 1;
    }

    if (CefStats_IsUiActive(playerid))
        CefStats_Hide(playerid);

    if (CefBackpack_IsUiActive(playerid))
        CefBackpack_Hide(playerid);

    if (CefClass_IsUiActive(playerid))
        CefClass_ForceHide(playerid);

    if (CefCallingCard_IsMenuActive(playerid))
        CefCallingCard_HideMenu(playerid);

    TopsUiOpen[playerid] = true;
    TopsUiShown[playerid] = false;
    TogglePlayerControllable(playerid, 0);
    CEF_ToggleChatInput(playerid, false);
    Cef_EnsureBrowser(playerid);
    PlayerPlaySound(playerid, 1039, 0.0, 0.0, 0.0);

    // Mount React view while CEF is still hidden, then show on ready / fallback timer.
    if (Cef_IsBrowserLive(playerid))
        CefTops_SendState(playerid);

    CefTops_CancelShowTimer(playerid);
    TopsShowTimer[playerid] = SetTimerEx("CefTops_ShowDeferred", TOPS_SHOW_DELAY_MS, false, "i", playerid);
    return 1;
}

stock CefTops_Hide(playerid)
{
    if (!TopsUiOpen[playerid])
        return 0;

    CefTops_CancelShowTimer(playerid);
    TopsUiOpen[playerid] = false;
    TopsUiShown[playerid] = false;

    if (Cef_IsBrowserLive(playerid))
        CEF_EmitEvent(playerid, BROWSER_UI, "tops:close");

    Cef_HideBrowser(playerid, true);
    TogglePlayerControllable(playerid, 1);
    return 1;
}

public CefTops_ShowDeferred(playerid)
{
    TopsShowTimer[playerid] = -1;
    if (!IsPlayerConnected(playerid))
        return 0;

    CefTops_ShowNow(playerid);
    return 1;
}

forward OnCefTopsReady(playerid, browserid);
public OnCefTopsReady(playerid, browserid)
{
    #pragma unused browserid

    if (!TopsUiOpen[playerid])
        return 1;

    // Refresh payload if needed, then early-show before the deferred timer.
    CefTops_SendState(playerid);
    CefTops_ShowNow(playerid);
    return 1;
}

forward OnCefTopsClose(playerid, browserid);
public OnCefTopsClose(playerid, browserid)
{
    #pragma unused browserid
    CefTops_Hide(playerid);
    return 1;
}

hook OnPlayerKeyStateChange(playerid, KEY:newkeys, KEY:oldkeys)
{
    if (!TopsUiOpen[playerid])
        return 1;

    if ((newkeys & KEY_NO) && !(oldkeys & KEY_NO))
    {
        CefTops_Hide(playerid);
        return 1;
    }

    return 1;
}
