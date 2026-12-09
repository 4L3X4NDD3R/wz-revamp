#include <pp-hooks>

#define CALLINGCARD_TOAST_MS      (2800)
#define CALLINGCARD_SHOW_DELAY_MS (200)

new bool:CallingCardMenuOpen[MAX_PLAYERS];
new bool:CallingCardMenuShown[MAX_PLAYERS];
new bool:CallingCardToastActive[MAX_PLAYERS];
new CallingCardToastTimer[MAX_PLAYERS];
new CallingCardShowTimer[MAX_PLAYERS];

forward CefCallingCard_ShowToast(viewerid, subjectid);
forward CefCallingCard_HideToast(playerid);
forward CefCallingCard_OpenMenu(playerid);
forward CefCallingCard_OpenAdminMenu(playerid);
forward CefCallingCard_HideMenu(playerid);
forward CefCallingCard_ToastExpired(playerid);
forward CefCallingCard_ShowMenuDeferred(playerid);
forward bool:CefCallingCard_IsMenuActive(playerid);
forward bool:CefCallingCard_IsToastActive(playerid);

stock bool:CefCallingCard_IsFocusedUiBlocking(playerid)
{
    if (CefCallingCard_IsMenuActive(playerid))
        return true;
    if (CefStats_IsUiActive(playerid))
        return true;
    if (CefTops_IsUiActive(playerid))
        return true;
    if (CefBackpack_IsUiActive(playerid))
        return true;
    if (CefClass_IsUiActive(playerid))
        return true;
    if (CefPerks_IsUiActive(playerid))
        return true;
    return false;
}

stock bool:CefCallingCard_IsMenuActive(playerid)
{
    return CallingCardMenuOpen[playerid];
}

stock bool:CefCallingCard_IsToastActive(playerid)
{
    return CallingCardToastActive[playerid];
}

stock CefCallingCard_CancelToastTimer(playerid)
{
    if (CallingCardToastTimer[playerid] != -1)
    {
        KillTimer(CallingCardToastTimer[playerid]);
        CallingCardToastTimer[playerid] = -1;
    }
}

stock CefCallingCard_CancelShowTimer(playerid)
{
    if (CallingCardShowTimer[playerid] != -1)
    {
        KillTimer(CallingCardShowTimer[playerid]);
        CallingCardShowTimer[playerid] = -1;
    }
}

hook OnGameModeInit()
{
    CEF_RegisterEvent("callingcard:ready", "OnCefCallingCardReady");
    CEF_RegisterEvent("callingcard:close", "OnCefCallingCardClose");
    CEF_RegisterEvent("callingcard:equip", "OnCefCallingCardEquip", Argument_String);
    CEF_RegisterEvent("callingcard:page", "OnCefCallingCardPage", Argument_String);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    CallingCardMenuOpen[playerid] = false;
    CallingCardMenuShown[playerid] = false;
    CallingCardToastActive[playerid] = false;
    CallingCardToastTimer[playerid] = -1;
    CallingCardShowTimer[playerid] = -1;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    CefCallingCard_CancelToastTimer(playerid);
    CefCallingCard_CancelShowTimer(playerid);
    CallingCardMenuOpen[playerid] = false;
    CallingCardMenuShown[playerid] = false;
    CallingCardToastActive[playerid] = false;
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    #pragma unused killerid
    #pragma unused reason
    if (CallingCardMenuOpen[playerid])
        CefCallingCard_HideMenu(playerid);
    if (CallingCardToastActive[playerid])
        CefCallingCard_HideToast(playerid);
    return 1;
}

stock CefCallingCard_BuildToastPayload(subjectid, output[], len)
{
    new name[MAX_PLAYER_NAME];
    new nameSafe[MAX_PLAYER_NAME];
    new clanTag[16];
    new clanSlug[16];
    new clanColor[12];
    new bannerKey[32];

    GetPlayerName(subjectid, name, sizeof name);
    CallingCards_SanitizePipe(name, nameSafe, sizeof nameSafe);

    clanTag[0] = '\0';
    clanSlug[0] = '\0';
    format(clanColor, sizeof clanColor, "444444");

    if (PlayerClan[subjectid][ClanID] > 0)
    {
        CallingCards_SanitizePipe(PlayerClan[subjectid][ClanTag], clanTag, sizeof clanTag);
        CallingCards_SlugFromTag(PlayerClan[subjectid][ClanTag], clanSlug, sizeof clanSlug);
        format(clanColor, sizeof clanColor, "%06x", PlayerClan[subjectid][ClanColor] >>> 8);
    }

    CallingCards_GetEquippedKey(subjectid, bannerKey, sizeof bannerKey);

    format(output, len, "%s|%s|%s|%s|%d|%s|%d",
           nameSafe, clanTag, clanSlug, clanColor,
           GetPlayerScore(subjectid), bannerKey, CALLINGCARD_TOAST_MS);
}

stock CefCallingCard_ShowToast(viewerid, subjectid)
{
    if (!IsPlayerConnected(viewerid) || !IsPlayerConnected(subjectid))
        return 0;
    if (!Player[viewerid][Logged] || !Player[subjectid][Logged])
        return 0;
    if (!Cef_IsPlayerReady(viewerid))
        return 0;
    if (CefCallingCard_IsFocusedUiBlocking(viewerid))
        return 0;

    new payload[192];
    CefCallingCard_BuildToastPayload(subjectid, payload, sizeof payload);

    CefCallingCard_CancelToastTimer(viewerid);
    CallingCardToastActive[viewerid] = true;

    Cef_EnsureBrowser(viewerid);
    CEF_EmitEvent(viewerid, BROWSER_UI, "callingcard:show", CEF_STR(payload));
    Cef_ShowBrowser(viewerid, false);
    CEF_FocusBrowser(viewerid, BROWSER_UI, false);
    CEF_ToggleChatInput(viewerid, true);

    CallingCardToastTimer[viewerid] = SetTimerEx("CefCallingCard_ToastExpired", CALLINGCARD_TOAST_MS + 200, false, "i", viewerid);
    return 1;
}

stock CefCallingCard_HideToast(playerid)
{
    CefCallingCard_CancelToastTimer(playerid);
    if (!CallingCardToastActive[playerid])
        return 0;

    CallingCardToastActive[playerid] = false;

    if (Cef_IsBrowserLive(playerid))
        CEF_EmitEvent(playerid, BROWSER_UI, "callingcard:toastclose");

    if (!CefCallingCard_IsFocusedUiBlocking(playerid) && !CallingCardMenuOpen[playerid])
        Cef_HideBrowser(playerid, true);

    return 1;
}

public CefCallingCard_ToastExpired(playerid)
{
    CallingCardToastTimer[playerid] = -1;
    if (!IsPlayerConnected(playerid))
        return 0;
    CefCallingCard_HideToast(playerid);
    return 1;
}

stock CefCallingCard_SendMenu(playerid)
{
    if (!Cef_IsBrowserLive(playerid))
        return 0;

    // Keep off the AMX stack: a 12k-cell local was corrupting the stack and
    // breaking every timer afterward (PlaytimeAfkCheck, WorldTimeTimer, etc.).
    static payload[12288];
    payload[0] = '\0';
    CallingCards_BuildMenuPage(playerid, CallingCardMenuPage[playerid], payload, sizeof payload);
    CEF_EmitEvent(playerid, BROWSER_UI, "callingcard:menu", CEF_STR(payload));
    return 1;
}

stock CefCallingCard_OpenMenu(playerid)
{
    if (!Player[playerid][Logged])
        return 0;

    if (CallingCardMenuOpen[playerid])
    {
        CefCallingCard_HideMenu(playerid);
        return 1;
    }

    if (CallingCardToastActive[playerid])
        CefCallingCard_HideToast(playerid);

    if (CefStats_IsUiActive(playerid))
        CefStats_Hide(playerid);
    if (CefTops_IsUiActive(playerid))
        CefTops_Hide(playerid);
    if (CefBackpack_IsUiActive(playerid))
        CefBackpack_Hide(playerid);
    if (CefClass_IsUiActive(playerid))
        CefClass_ForceHide(playerid);
    if (CefPerks_IsUiActive(playerid))
        CefPerks_Hide(playerid);

    CallingCards_SetAdminBrowse(playerid, false);
    CallingCards_TryUnlockAll(playerid);
    CallingCardMenuPage[playerid] = 0;
    CallingCardMenuOpen[playerid] = true;
    CallingCardMenuShown[playerid] = false;

    TogglePlayerControllable(playerid, 0);
    CEF_ToggleChatInput(playerid, false);
    Cef_EnsureBrowser(playerid);
    PlayerPlaySound(playerid, 1039, 0.0, 0.0, 0.0);

    // Mount menu while hidden; show on callingcard:ready or deferred fallback.
    if (Cef_IsBrowserLive(playerid))
        CefCallingCard_SendMenu(playerid);

    CefCallingCard_CancelShowTimer(playerid);
    CallingCardShowTimer[playerid] = SetTimerEx("CefCallingCard_ShowMenuDeferred", CALLINGCARD_SHOW_DELAY_MS, false, "i", playerid);
    return 1;
}

stock CefCallingCard_OpenAdminMenu(playerid)
{
    if (!Player[playerid][Logged])
        return 0;

    if (CallingCardMenuOpen[playerid])
        CefCallingCard_HideMenu(playerid);

    if (CallingCardToastActive[playerid])
        CefCallingCard_HideToast(playerid);

    if (CefStats_IsUiActive(playerid))
        CefStats_Hide(playerid);
    if (CefTops_IsUiActive(playerid))
        CefTops_Hide(playerid);
    if (CefBackpack_IsUiActive(playerid))
        CefBackpack_Hide(playerid);
    if (CefClass_IsUiActive(playerid))
        CefClass_ForceHide(playerid);

    CallingCards_SetAdminBrowse(playerid, true);
    CallingCardMenuPage[playerid] = 0;
    CallingCardMenuOpen[playerid] = true;
    CallingCardMenuShown[playerid] = false;

    TogglePlayerControllable(playerid, 0);
    CEF_ToggleChatInput(playerid, false);
    Cef_EnsureBrowser(playerid);
    PlayerPlaySound(playerid, 1039, 0.0, 0.0, 0.0);

    if (Cef_IsBrowserLive(playerid))
        CefCallingCard_SendMenu(playerid);

    CefCallingCard_CancelShowTimer(playerid);
    CallingCardShowTimer[playerid] = SetTimerEx("CefCallingCard_ShowMenuDeferred", CALLINGCARD_SHOW_DELAY_MS, false, "i", playerid);
    return 1;
}

stock CefCallingCard_ShowMenuNow(playerid)
{
    if (!CallingCardMenuOpen[playerid] || CallingCardMenuShown[playerid])
        return 0;

    CefCallingCard_CancelShowTimer(playerid);
    CallingCardMenuShown[playerid] = true;

    Cef_ShowBrowser(playerid, false);
    CEF_FocusBrowser(playerid, BROWSER_UI, true);
    CEF_ToggleHudComponent(playerid, HUD_COMPONENT_ALL, false);
    return 1;
}

public CefCallingCard_ShowMenuDeferred(playerid)
{
    CallingCardShowTimer[playerid] = -1;
    if (!IsPlayerConnected(playerid) || !CallingCardMenuOpen[playerid])
        return 0;

    CefCallingCard_ShowMenuNow(playerid);
    return 1;
}

stock CefCallingCard_HideMenu(playerid)
{
    CefCallingCard_CancelShowTimer(playerid);

    if (!CallingCardMenuOpen[playerid])
        return 0;

    CallingCardMenuOpen[playerid] = false;
    CallingCardMenuShown[playerid] = false;
    CallingCards_SetAdminBrowse(playerid, false);

    if (Cef_IsBrowserLive(playerid))
    {
        CEF_EmitEvent(playerid, BROWSER_UI, "callingcard:close");
        CEF_FocusBrowser(playerid, BROWSER_UI, false);
    }

    Cef_HideBrowser(playerid, true);
    TogglePlayerControllable(playerid, 1);
    CEF_ToggleChatInput(playerid, true);
    return 1;
}

forward OnCefCallingCardReady(playerid, browserid);
public OnCefCallingCardReady(playerid, browserid)
{
    #pragma unused browserid
    if (!CallingCardMenuOpen[playerid])
        return 1;

    CefCallingCard_SendMenu(playerid);
    CefCallingCard_ShowMenuNow(playerid);
    return 1;
}

forward OnCefCallingCardClose(playerid, browserid);
public OnCefCallingCardClose(playerid, browserid)
{
    #pragma unused browserid
    CefCallingCard_HideMenu(playerid);
    return 1;
}

forward OnCefCallingCardEquip(playerid, browserid, const key[]);
public OnCefCallingCardEquip(playerid, browserid, const key[])
{
    #pragma unused browserid

    if (!CallingCardMenuOpen[playerid])
        return 1;

    new result;
    if (CallingCards_IsAdminBrowse(playerid))
        result = CallingCards_AdminEquip(playerid, key);
    else
        result = CallingCards_Equip(playerid, key);

    if (result == 1)
    {
        new displayName[48];
        CallingCards_GetDisplayName(key, displayName, sizeof displayName);
        format(szString, sizeof(szString), "{00FF00}[WZ] Banner equipado: %s", displayName);
        SendClientMessage(playerid, -1, szString);
        PlayerPlaySound(playerid, 1052, 0.0, 0.0, 0.0);
        CefCallingCard_SendMenu(playerid);
    }
    else if (result == -1)
    {
        SendClientMessage(playerid, -1, "{FF5555}[WZ] Ese banner sigue bloqueado.");
    }
    return 1;
}

forward OnCefCallingCardPage(playerid, browserid, const pageStr[]);
public OnCefCallingCardPage(playerid, browserid, const pageStr[])
{
    #pragma unused browserid

    if (!CallingCardMenuOpen[playerid])
        return 1;

    new page = strval(pageStr);
    CallingCardMenuPage[playerid] = page;
    CefCallingCard_SendMenu(playerid);
    return 1;
}

hook OnPlayerKeyStateChange(playerid, KEY:newkeys, KEY:oldkeys)
{
    if (!CallingCardMenuOpen[playerid])
        return 1;

    if ((newkeys & KEY_NO) && !(oldkeys & KEY_NO))
    {
        CefCallingCard_HideMenu(playerid);
        return 1;
    }
    return 1;
}

CMD:callingcard(playerid, params[])
{
    #pragma unused params

    if (!Player[playerid][Logged])
        return SendWZMessage(playerid, COLOR_CRIMSON, "Debes estar logueado.");

    CefCallingCard_OpenMenu(playerid);
    return 1;
}

// Preview the death toast for anyone (own card or another player's).
CMD:testcc(playerid, params[])
{
    if (!Player[playerid][Logged])
        return SendWZMessage(playerid, COLOR_CRIMSON, "Debes estar logueado.");

    new targetid = playerid;
    if (!isnull(params))
    {
        if (sscanf(params, "u", targetid))
            return SendWZMessage(playerid, COLOR_CRIMSON, "Uso: /testcc [id/nombre]");

        if (!IsPlayerConnected(targetid) || targetid == INVALID_PLAYER_ID)
            return SendWZMessage(playerid, COLOR_CRIMSON, "Jugador no conectado o inexistente.");

        if (!Player[targetid][Logged])
            return SendWZMessage(playerid, COLOR_CRIMSON, "Ese jugador no esta logueado.");
    }

    if (CallingCardMenuOpen[playerid])
        CefCallingCard_HideMenu(playerid);

    if (!Cef_IsPlayerReady(playerid))
        return SendWZMessage(playerid, COLOR_CRIMSON, "CEF no esta listo todavia.");

    if (!CefCallingCard_ShowToast(playerid, targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON, "No se pudo mostrar la calling card.");

    new name[MAX_PLAYER_NAME];
    GetPlayerName(targetid, name, sizeof name);
    format(szString, sizeof szString, "{00FF00}[WZ] Vista previa de calling card: %s", name);
    SendClientMessage(playerid, -1, szString);
    return 1;
}
