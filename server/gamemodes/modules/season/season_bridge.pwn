// Only season file that reads gamemode state (player, clan, admin, AFK, CEF panels).
// If those systems change, adjust this file only.

stock Season_AccountId(playerid)
{
    return Player[playerid][ID];
}

stock bool:Season_IsLogged(playerid)
{
    if (!IsPlayerConnected(playerid))
        return false;
    return Player[playerid][Logged];
}

stock Season_ClanId(playerid)
{
    new clanid = PlayerClan[playerid][ClanID];
    if (clanid < 0)
        clanid = 0;
    return clanid;
}

stock Season_ClanTag(playerid, dest[], len = sizeof dest)
{
    if (Season_ClanId(playerid) == 0 || PlayerClan[playerid][ClanTag][0] == EOS)
        return strcopy(dest, "SIN CLAN", len);
    return strcopy(dest, PlayerClan[playerid][ClanTag], len);
}

stock Season_ClanColor(playerid)
{
    if (Season_ClanId(playerid) == 0)
        return 0xFFFFFFFF;
    return PlayerClan[playerid][ClanColor];
}

// Players in the main world, alive and not in random mode can take part in season events.
stock bool:Season_CanJoinEvent(playerid)
{
    if (!Season_IsLogged(playerid) || RandomMode[playerid])
        return false;
    if (GetPlayerVirtualWorld(playerid) != 0 || GetPlayerInterior(playerid) != 0)
        return false;
    new Float:health;
    GetPlayerHealth(playerid, health);
    return health > 0.0;
}

stock Season_GiveMoney(playerid, amount)
{
    return Economy_GiveMoney(playerid, amount);
}

stock Season_AccountName(playerid, dest[], len = sizeof dest)
{
    return GetAccountName(playerid, dest, len);
}

stock bool:Season_HasStaffLevel(playerid, level)
{
    return Player[playerid][AdminLevel] >= level;
}

stock bool:Season_IsAfk(playerid)
{
    return IsPlayerPlaytimeAfk(playerid);
}

stock bool:Season_IsInAuth(playerid)
{
    return CefAuth_IsPending(playerid);
}

stock Season_CloseOtherPanels(playerid)
{
    if (CefTops_IsUiActive(playerid))
        CefTops_Hide(playerid);
    if (CefStats_IsUiActive(playerid))
        CefStats_Hide(playerid);
    if (CefBackpack_IsUiActive(playerid))
        CefBackpack_Hide(playerid);
    if (CefClass_IsUiActive(playerid))
        CefClass_ForceHide(playerid);
    if (CefCallingCard_IsMenuActive(playerid))
        CefCallingCard_HideMenu(playerid);
    if (CefPerks_IsUiActive(playerid))
        CefPerks_Hide(playerid);
    return 1;
}

stock Season_Msg(playerid, const text[])
{
    new line[176];
    format(line, sizeof line, "[TEMPORADA] {FFFFFF}%s", text);
    SendClientMessage(playerid, COLOR_SEASON, line);
    return 1;
}

stock Season_MsgAll(const text[])
{
    foreach (new i : Player)
    {
        if (Season_IsLogged(i))
            Season_Msg(i, text);
    }
    return 1;
}

stock Season_Error(playerid, const text[])
{
    return SendWZMessage(playerid, COLOR_CRIMSON, text);
}

stock Odi_Msg(playerid, const text[])
{
    new line[176];
    format(line, sizeof line, "[ODI] {FFFFFF}%s", text);
    SendClientMessage(playerid, COLOR_ODI, line);
    return 1;
}
