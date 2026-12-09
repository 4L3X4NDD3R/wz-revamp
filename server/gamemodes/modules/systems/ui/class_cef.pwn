#include <pp-hooks>

new bool:ClassUiOpen[MAX_PLAYERS];
new bool:ClassUiShown[MAX_PLAYERS];
new       ClassShowTimer[MAX_PLAYERS];

#define CLASS_UI_SHOW_DELAY_MS (200)

hook OnGameModeInit()
{
    CEF_RegisterEvent("class:ready",  "OnCefClassReady");
    CEF_RegisterEvent("class:select", "OnCefClassSelect", Argument_String);
    CEF_RegisterEvent("class:close",  "OnCefClassClose");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    ClassUiOpen[playerid]  = false;
    ClassUiShown[playerid] = false;
    ClassShowTimer[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason

    if (ClassShowTimer[playerid] != 0)
    {
        KillTimer(ClassShowTimer[playerid]);
        ClassShowTimer[playerid] = 0;
    }

    ClassUiOpen[playerid]  = false;
    ClassUiShown[playerid] = false;
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    #pragma unused killerid
    #pragma unused reason

    if (ClassUiOpen[playerid])
        CefClass_Hide(playerid);
    return 1;
}

stock bool:CefClass_IsUiActive(playerid)
{
    return ClassUiOpen[playerid];
}

stock CefClass_SendState(playerid)
{
    if (!Cef_IsBrowserLive(playerid))
        return 0;

    new payload[512];
    new line[64];
    new key[24];
    new available, limit, disabled;

    // Use ';' between rows - CEF string args are safer without raw newlines.
    format(payload, sizeof payload, "%d|%d|%d",
        _:SpecialtiesEnabled,
        OnlinePlayers,
        _:ClassSelection_MustForceStay(playerid));

    for (new i = 0; i < CLASS_LIST_SIZE; i++)
    {
        new E_CLASSES:classid = ClassByIndex[i];
        GetClassListKey(classid, key, sizeof key);
        ClassSelection_GetSlotState(playerid, classid, available, limit, disabled);
        format(line, sizeof line, ";%s|%d|%d|%d", key, available, limit, disabled);
        strcat(payload, line, sizeof payload);
    }

    CEF_EmitEvent(playerid, BROWSER_UI, "class:init", CEF_STR(payload));
    return 1;
}

stock CefClass_ShowNow(playerid)
{
    if (!ClassUiOpen[playerid] || ClassUiShown[playerid])
        return 0;

    if (ClassShowTimer[playerid] != 0)
    {
        KillTimer(ClassShowTimer[playerid]);
        ClassShowTimer[playerid] = 0;
    }

    ClassUiShown[playerid] = true;
    // Focused UI: hide native GTA HUD (radar/weapons). Do not use overlay_auth
    // (that also shows the black_screen TextDraw).
    Cef_ShowBrowser(playerid, false);
    CEF_ToggleHudComponent(playerid, HUD_COMPONENT_ALL, false);
    return 1;
}

stock CefClass_Open(playerid)
{
    if (ClassUiOpen[playerid])
    {
        CefClass_SendState(playerid);
        return 1;
    }

    if (CefBackpack_IsUiActive(playerid))
        CefBackpack_Hide(playerid);

    ClassUiOpen[playerid]  = true;
    ClassUiShown[playerid] = false;
    TogglePlayerControllable(playerid, 0);
    CEF_ToggleChatInput(playerid, false);
    Cef_EnsureBrowser(playerid);
    PlayerPlaySound(playerid, 1039, 0.0, 0.0, 0.0);

    if (!Cef_IsBrowserLive(playerid))
    {
        if (ClassShowTimer[playerid] != 0)
            KillTimer(ClassShowTimer[playerid]);
        ClassShowTimer[playerid] =
            SetTimerEx("CefClass_ShowDeferred", CLASS_UI_SHOW_DELAY_MS, false, "i", playerid);
        return 1;
    }

    // Show first so class:init paints on a live surface. Emitting while hidden
    // freezes the previous view (login) in the client texture until the next paint.
    Cef_ShowBrowser(playerid, false);
    CefClass_SendState(playerid);
    ClassUiShown[playerid] = true;
    return 1;
}

stock CefClass_Hide(playerid)
{
    if (!ClassUiOpen[playerid])
        return 0;

    if (ClassSelection_MustForceStay(playerid))
    {
        new className[32];
        GetClassName(E_CLASSES:Player[playerid][Class], className, sizeof className);
        format(szString, sizeof szString,
               "Debes cambiar de clase. La clase %s esta desactivada hasta que haya %d jugadores.",
               className, MIN_PLAYERS_FOR_SPECIALTIES);
        SendWZMessage(playerid, COLOR_CRIMSON, szString);
        CefClass_SendState(playerid);
        return 0;
    }

    ClassUiOpen[playerid]  = false;
    ClassUiShown[playerid] = false;

    if (ClassShowTimer[playerid] != 0)
    {
        KillTimer(ClassShowTimer[playerid]);
        ClassShowTimer[playerid] = 0;
    }

    if (Cef_IsBrowserLive(playerid))
        CEF_EmitEvent(playerid, BROWSER_UI, "class:close");

    // restore_hud=true brings back radar/weapons after CEF focus hid them.
    Cef_HideBrowser(playerid, true);
    TogglePlayerControllable(playerid, 1);
    return 1;
}

stock CefClass_ForceHide(playerid)
{
    ClassUiOpen[playerid]  = false;
    ClassUiShown[playerid] = false;

    if (ClassShowTimer[playerid] != 0)
    {
        KillTimer(ClassShowTimer[playerid]);
        ClassShowTimer[playerid] = 0;
    }

    if (Cef_IsBrowserLive(playerid))
        CEF_EmitEvent(playerid, BROWSER_UI, "class:close");

    Cef_HideBrowser(playerid, true);
    TogglePlayerControllable(playerid, 1);
    return 1;
}

public CefClass_OnBrowserCreated(playerid, browserid, bool:success, E_CEF_CREATE_STATUS:code, const reason[])
{
    #pragma unused browserid, code, reason

    if (!success)
    {
        if (ClassUiOpen[playerid])
            CefClass_ForceHide(playerid);
        return 0;
    }

    if (ClassUiOpen[playerid] && !ClassUiShown[playerid])
    {
        Cef_ShowBrowser(playerid, false);
        CefClass_SendState(playerid);
        ClassUiShown[playerid] = true;
    }

    return 1;
}

forward CefClass_ShowDeferred(playerid);
public CefClass_ShowDeferred(playerid)
{
    ClassShowTimer[playerid] = 0;
    if (!IsPlayerConnected(playerid) || !ClassUiOpen[playerid])
        return 0;

    if (!Cef_IsBrowserLive(playerid))
        return 0;

    Cef_ShowBrowser(playerid, false);
    CefClass_SendState(playerid);
    ClassUiShown[playerid] = true;
    return 1;
}

forward OnCefClassReady(playerid, browserid);
public OnCefClassReady(playerid, browserid)
{
    #pragma unused browserid
    if (!ClassUiOpen[playerid])
        return 1;

    CefClass_ShowNow(playerid);
    return 1;
}

forward OnCefClassSelect(playerid, browserid, const key[]);
public OnCefClassSelect(playerid, browserid, const key[])
{
    #pragma unused browserid

    if (!ClassUiOpen[playerid])
        return 0;

    new E_CLASSES:selected = ClassSelection_FromKey(key);
    if (selected == CLASS_NONE)
        return 0;

    if (!ApplyClassSelection(playerid, selected))
    {
        CefClass_SendState(playerid);
        return 1;
    }

    // Successful pick always closes (even if forceStay was set for old class).
    CefClass_ForceHide(playerid);
    return 1;
}

forward OnCefClassClose(playerid, browserid);
public OnCefClassClose(playerid, browserid)
{
    #pragma unused browserid
    CefClass_Hide(playerid);
    return 1;
}

// Enter often never reaches CEF; Space/sprint drives confirm like backpack.
hook OnPlayerKeyStateChange(playerid, KEY:newkeys, KEY:oldkeys)
{
    if (!ClassUiOpen[playerid] || !ClassUiShown[playerid] || !Cef_IsBrowserLive(playerid))
        return 1;

    if ((newkeys & KEY_SPRINT) && !(oldkeys & KEY_SPRINT))
    {
        CEF_EmitEvent(playerid, BROWSER_UI, "class:confirm");
        return 1;
    }

    return 1;
}
