#include <pp-hooks>

#define PERKS_SHOW_DELAY_MS (200)

new bool:PerksMenuOpen[MAX_PLAYERS];
new bool:PerksMenuShown[MAX_PLAYERS];
new PerksShowTimer[MAX_PLAYERS] = {-1, ...};

forward CefPerks_ShowDeferred(playerid);

stock bool:CefPerks_IsUiActive(playerid)
{
    return PerksMenuOpen[playerid];
}

stock CefPerks_CancelShowTimer(playerid)
{
    if (PerksShowTimer[playerid] != -1)
    {
        KillTimer(PerksShowTimer[playerid]);
        PerksShowTimer[playerid] = -1;
    }
}

hook OnGameModeInit()
{
    CEF_RegisterEvent("perks:ready", "OnCefPerksReady");
    CEF_RegisterEvent("perks:close", "OnCefPerksClose");
    CEF_RegisterEvent("perks:buy", "OnCefPerksBuy", Argument_String);
    CEF_RegisterEvent("perks:equip", "OnCefPerksEquip", Argument_String);
    CEF_RegisterEvent("perks:unequip", "OnCefPerksUnequip", Argument_String);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    PerksMenuOpen[playerid] = false;
    PerksMenuShown[playerid] = false;
    PerksShowTimer[playerid] = -1;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    CefPerks_CancelShowTimer(playerid);
    PerksMenuOpen[playerid] = false;
    PerksMenuShown[playerid] = false;
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    #pragma unused killerid, reason
    if (PerksMenuOpen[playerid])
        CefPerks_Hide(playerid);
    return 1;
}

stock CefPerks_BuildPayload(playerid, output[], len)
{
    new secs;
    new swap = Perks_GetSwapState(playerid, secs);
    new swapCode[16];
    switch (swap)
    {
        case PERK_SWAP_OK: strcopy(swapCode, "ok", sizeof swapCode);
        case PERK_SWAP_CANON: strcopy(swapCode, "canon", sizeof swapCode);
        default: strcopy(swapCode, "window_closed", sizeof swapCode);
    }

    new s1[20], s2[20], s3[20];
    Perks_SlotKey(playerid, 0, s1, sizeof s1);
    Perks_SlotKey(playerid, 1, s2, sizeof s2);
    Perks_SlotKey(playerid, 2, s3, sizeof s3);

    format(output, len,
           "{\"cycle\":%d,\"money\":%d,\"swap\":\"%s\",\"swapSecs\":%d,\"loaded\":%s,\"slots\":[\"%s\",\"%s\",\"%s\"],\"perks\":[",
           gPerksCycleId, GetPlayerMoney(playerid), swapCode, secs,
           PerkPlayerLoaded[playerid] ? ("true") : ("false"), s1, s2, s3);

    new entry[640], nameEsc[48], descEsc[192], req[96], reqEsc[128];
    new bool:first = true;
    for (new i = 0; i < PERK_COUNT; i++)
    {
        if (!PerkDefs[i][PerkDefined])
            continue;

        CallingCards_JsonEscape(PerkDefs[i][PerkName], nameEsc, sizeof nameEsc);
        CallingCards_JsonEscape(PerkDefs[i][PerkDesc], descEsc, sizeof descEsc);

        new bool:passive = PerkDefs[i][PerkKind] == PERK_KIND_PASSIVE;
        new perkState = passive ? PERK_STATE_LOCKED : Perks_GetState(playerid, i);
        new progress = passive ? 0 : Perks_GetProgress(playerid, i);
        new needed = passive ? 0 : PerkDefs[i][PerkUnlockAmount];
        if (passive)
            reqEsc[0] = EOS;
        else
        {
            Perks_FormatRequirement(i, req, sizeof req);
            CallingCards_JsonEscape(req, reqEsc, sizeof reqEsc);
        }

        format(entry, sizeof entry,
               "%s{\"key\":\"%s\",\"name\":\"%s\",\"desc\":\"%s\",\"branch\":%d,\"kind\":%d,\"state\":%d,\"price\":%d,\"progress\":%d,\"needed\":%d,\"req\":\"%s\",\"active\":%s,\"order\":%d}",
               first ? ("") : (","),
               PerkKeys[i], nameEsc, descEsc,
               PerkDefs[i][PerkBranch], PerkDefs[i][PerkKind], perkState,
               PerkDefs[i][PerkPrice], progress, needed, reqEsc,
               (passive && Perks_IsPassiveActive(playerid, i)) ? ("true") : ("false"),
               PerkDefs[i][PerkSortOrder]);

        if (strlen(output) + strlen(entry) + 2 >= len)
            break;
        strcat(output, entry, len);
        first = false;
    }

    strcat(output, "]}", len);
    return 1;
}

stock CefPerks_Send(playerid)
{
    if (!Cef_IsBrowserLive(playerid))
        return 0;

    // Keep off the AMX stack (see CefCallingCard_SendMenu).
    static payload[8192];
    payload[0] = EOS;
    CefPerks_BuildPayload(playerid, payload, sizeof payload);
    CEF_EmitEvent(playerid, BROWSER_UI, "perks:menu", CEF_STR(payload));
    return 1;
}

stock CefPerks_Refresh(playerid)
{
    if (!IsPlayerConnected(playerid) || !PerksMenuOpen[playerid])
        return 0;
    return CefPerks_Send(playerid);
}

stock CefPerks_RefreshAll()
{
    foreach (new i : Player)
    {
        if (PerksMenuOpen[i])
            CefPerks_Send(i);
    }
    return 1;
}

stock CefPerks_Notice(playerid, const text[])
{
    if (Cef_IsBrowserLive(playerid))
        CEF_EmitEvent(playerid, BROWSER_UI, "perks:notice", CEF_STR(text));
    return 1;
}

stock CefPerks_Open(playerid)
{
    if (!Player[playerid][Logged])
        return 0;

    if (PerksMenuOpen[playerid])
    {
        CefPerks_Hide(playerid);
        return 1;
    }

    if (CefCallingCard_IsToastActive(playerid))
        CefCallingCard_HideToast(playerid);
    if (CefCallingCard_IsMenuActive(playerid))
        CefCallingCard_HideMenu(playerid);
    if (CefStats_IsUiActive(playerid))
        CefStats_Hide(playerid);
    if (CefTops_IsUiActive(playerid))
        CefTops_Hide(playerid);
    if (CefBackpack_IsUiActive(playerid))
        CefBackpack_Hide(playerid);
    if (CefClass_IsUiActive(playerid))
        CefClass_ForceHide(playerid);

    PerksMenuOpen[playerid] = true;
    PerksMenuShown[playerid] = false;
    Perks_HoldSwapWindow(playerid);

    TogglePlayerControllable(playerid, 0);
    CEF_ToggleChatInput(playerid, false);
    Cef_EnsureBrowser(playerid);
    PlayerPlaySound(playerid, 1039, 0.0, 0.0, 0.0);

    if (Cef_IsBrowserLive(playerid))
        CefPerks_Send(playerid);

    CefPerks_CancelShowTimer(playerid);
    PerksShowTimer[playerid] = SetTimerEx("CefPerks_ShowDeferred", PERKS_SHOW_DELAY_MS, false, "i", playerid);
    return 1;
}

stock CefPerks_ShowNow(playerid)
{
    if (!PerksMenuOpen[playerid] || PerksMenuShown[playerid])
        return 0;

    CefPerks_CancelShowTimer(playerid);
    PerksMenuShown[playerid] = true;

    Cef_ShowBrowser(playerid, false);
    CEF_FocusBrowser(playerid, BROWSER_UI, true);
    CEF_ToggleHudComponent(playerid, HUD_COMPONENT_ALL, false);
    return 1;
}

public CefPerks_ShowDeferred(playerid)
{
    PerksShowTimer[playerid] = -1;
    if (!IsPlayerConnected(playerid) || !PerksMenuOpen[playerid])
        return 0;
    CefPerks_ShowNow(playerid);
    return 1;
}

stock CefPerks_Hide(playerid)
{
    CefPerks_CancelShowTimer(playerid);

    if (!PerksMenuOpen[playerid])
        return 0;

    PerksMenuOpen[playerid] = false;
    PerksMenuShown[playerid] = false;
    Perks_ReleaseSwapWindow(playerid);

    if (Cef_IsBrowserLive(playerid))
    {
        CEF_EmitEvent(playerid, BROWSER_UI, "perks:close");
        CEF_FocusBrowser(playerid, BROWSER_UI, false);
    }

    Cef_HideBrowser(playerid, true);
    TogglePlayerControllable(playerid, 1);
    CEF_ToggleChatInput(playerid, true);
    return 1;
}

forward OnCefPerksReady(playerid, browserid);
public OnCefPerksReady(playerid, browserid)
{
    #pragma unused browserid
    if (!PerksMenuOpen[playerid])
        return 1;

    CefPerks_Send(playerid);
    CefPerks_ShowNow(playerid);
    return 1;
}

forward OnCefPerksClose(playerid, browserid);
public OnCefPerksClose(playerid, browserid)
{
    #pragma unused browserid
    CefPerks_Hide(playerid);
    return 1;
}

stock CefPerks_SwapError(playerid)
{
    new secs;
    if (Perks_GetSwapState(playerid, secs) == PERK_SWAP_CANON)
        CefPerks_Notice(playerid, "Evento canonico en curso: no puedes cambiar tus perks.");
    else
        CefPerks_Notice(playerid, "Solo puedes cambiar tus perks al reaparecer.");
    return 1;
}

forward OnCefPerksBuy(playerid, browserid, const key[]);
public OnCefPerksBuy(playerid, browserid, const key[])
{
    #pragma unused browserid
    if (!PerksMenuOpen[playerid])
        return 1;

    new perk = Perks_IndexOfKey(key);
    new result = Perks_Buy(playerid, perk);
    new line[128];
    switch (result)
    {
        case 1:
        {
            format(line, sizeof line, "Compraste %s por $%d.", PerkDefs[perk][PerkName], PerkDefs[perk][PerkPrice]);
            Perks_Msg(playerid, line);
            CefPerks_Notice(playerid, line);
            PlayerPlaySound(playerid, 1052, 0.0, 0.0, 0.0);
        }
        case -1: CefPerks_Notice(playerid, "Todavia no cumples el requisito de esa perk.");
        case -2: CefPerks_Notice(playerid, "Ya tienes esa perk.");
        case -3: CefPerks_Notice(playerid, "No tienes dinero suficiente.");
        default: CefPerks_Notice(playerid, "Perk invalida.");
    }
    CefPerks_Send(playerid);
    return 1;
}

forward OnCefPerksEquip(playerid, browserid, const data[]);
public OnCefPerksEquip(playerid, browserid, const data[])
{
    #pragma unused browserid
    if (!PerksMenuOpen[playerid])
        return 1;

    new sep = strfind(data, "|");
    if (sep <= 0)
        return 1;

    new slotStr[4], key[32];
    strmid(slotStr, data, 0, sep, sizeof slotStr);
    strmid(key, data, sep + 1, strlen(data), sizeof key);

    new perk = Perks_IndexOfKey(key);
    new result = Perks_SetSlot(playerid, strval(slotStr), perk);
    switch (result)
    {
        case 1:
        {
            new line[96];
            format(line, sizeof line, "%s equipada.", PerkDefs[perk][PerkName]);
            CefPerks_Notice(playerid, line);
            PlayerPlaySound(playerid, 1052, 0.0, 0.0, 0.0);
        }
        case -1: CefPerks_SwapError(playerid);
        case -2: CefPerks_Notice(playerid, "Primero tienes que comprar esa perk.");
        default: CefPerks_Notice(playerid, "No se pudo equipar.");
    }
    CefPerks_Send(playerid);
    return 1;
}

forward OnCefPerksUnequip(playerid, browserid, const slotStr[]);
public OnCefPerksUnequip(playerid, browserid, const slotStr[])
{
    #pragma unused browserid
    if (!PerksMenuOpen[playerid])
        return 1;

    if (Perks_ClearSlot(playerid, strval(slotStr)) == -1)
        CefPerks_SwapError(playerid);
    CefPerks_Send(playerid);
    return 1;
}

hook OnPlayerKeyStateChange(playerid, KEY:newkeys, KEY:oldkeys)
{
    if (!PerksMenuOpen[playerid])
        return 1;

    if ((newkeys & KEY_NO) && !(oldkeys & KEY_NO))
        CefPerks_Hide(playerid);
    return 1;
}

CMD:perks(playerid, params[])
{
    #pragma unused params
    if (!Player[playerid][Logged])
        return SendWZMessage(playerid, COLOR_CRIMSON, "Debes estar logueado.");
    if (!Perks_IsEnabled())
        return 0;

    CefPerks_Open(playerid);
    return 1;
}
