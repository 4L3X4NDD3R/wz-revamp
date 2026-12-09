#include <pp-hooks>

#define STATS_SHOW_DELAY_MS (200)

new bool:StatsUiOpen[MAX_PLAYERS];
new bool:StatsUiShown[MAX_PLAYERS];
new StatsUiTarget[MAX_PLAYERS];
new StatsShowTimer[MAX_PLAYERS];

forward CefStats_Open(playerid, targetid);
forward CefStats_Hide(playerid);
forward CefStats_ShowDeferred(playerid);

stock BuildStatsPayload(targetid, output[], len)
{
    if (!IsPlayerConnected(targetid) || !Player[targetid][Logged])
    {
        output[0] = '\0';
        return 0;
    }

    new name[MAX_PLAYER_NAME];
    new nameSafe[MAX_PLAYER_NAME];
    new clanRaw[48];
    new clan[48];
    new rankRaw[32];
    new rank[32];
    new nickRaw[MAX_PLAYER_NAME];
    new nick[MAX_PLAYER_NAME];
    new className[32];
    new classSafe[32];
    new cardKey[32];
    new cardName[48];
    new cardSafe[48];
    new Float:kd;
    new kills = Player[targetid][Kills];
    new deaths = Player[targetid][Deaths];
    new captures = Player[targetid][Captures];
    new playtime = GetPlayerPlaytime(targetid);
    new score = GetPlayerScore(targetid);
    new money = GetPlayerMoney(targetid);
    new vip = Player[targetid][VIPLevel];
    new streak = GetKillStreak(targetid);
    new bestStreak = Player[targetid][BestKillStreak];
    new heals = Player[targetid][HealsGiven];
    new ammo = Player[targetid][AmmoGiven];

    GetPlayerName(targetid, name, sizeof name);
    CallingCards_SanitizePipe(name, nameSafe, sizeof nameSafe);

    new denom = deaths;
    if (denom < 1)
        denom = 1;
    kd = float(kills) / float(denom);

    if (PlayerClan[targetid][ClanID] > 0)
    {
        if (PlayerClan[targetid][ClanTag][0] != '\0')
            format(clanRaw, sizeof clanRaw, "%s %s", PlayerClan[targetid][ClanTag], PlayerClan[targetid][ClanName]);
        else
            format(clanRaw, sizeof clanRaw, "%s", PlayerClan[targetid][ClanName]);
    }
    else
        format(clanRaw, sizeof clanRaw, "Sin clan");
    CallingCards_SanitizePipe(clanRaw, clan, sizeof clan);

    if (PlayerRank[targetid][Name][0] != '\0')
        format(rankRaw, sizeof rankRaw, "%s", PlayerRank[targetid][Name]);
    else
        format(rankRaw, sizeof rankRaw, "-");
    CallingCards_SanitizePipe(rankRaw, rank, sizeof rank);

    if (PlayerClan[targetid][ClanNickname][0] != '\0')
        format(nickRaw, sizeof nickRaw, "%s", PlayerClan[targetid][ClanNickname]);
    else
        format(nickRaw, sizeof nickRaw, "-");
    CallingCards_SanitizePipe(nickRaw, nick, sizeof nick);

    GetClassName(E_CLASSES:Player[targetid][Class], className, sizeof className);
    CallingCards_SanitizePipe(className, classSafe, sizeof classSafe);

    CallingCards_GetEquippedKey(targetid, cardKey, sizeof cardKey);
    CallingCards_GetDisplayName(cardKey, cardName, sizeof cardName);
    CallingCards_SanitizePipe(cardName, cardSafe, sizeof cardSafe);

    format(output, len,
        "name|%s;kills|%d;deaths|%d;kd|%.2f;captures|%d;playtime|%d;score|%d;money|%d;clan|%s;rank|%s;nick|%s;class|%s;vip|%d;streak|%d;beststreak|%d;heals|%d;ammo|%d;card|%s",
        nameSafe, kills, deaths, kd, captures, playtime, score, money, clan, rank, nick,
        classSafe, vip, streak, bestStreak, heals, ammo, cardSafe);
    return 1;
}

hook OnGameModeInit()
{
    CEF_RegisterEvent("stats:ready", "OnCefStatsReady");
    CEF_RegisterEvent("stats:close", "OnCefStatsClose");
    return 1;
}

hook OnPlayerConnect(playerid)
{
    StatsUiOpen[playerid] = false;
    StatsUiShown[playerid] = false;
    StatsUiTarget[playerid] = INVALID_PLAYER_ID;
    StatsShowTimer[playerid] = -1;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    if (StatsShowTimer[playerid] != -1)
    {
        KillTimer(StatsShowTimer[playerid]);
        StatsShowTimer[playerid] = -1;
    }
    StatsUiOpen[playerid] = false;
    StatsUiShown[playerid] = false;
    StatsUiTarget[playerid] = INVALID_PLAYER_ID;
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    #pragma unused killerid
    #pragma unused reason

    if (StatsUiOpen[playerid])
        CefStats_Hide(playerid);
    return 1;
}

stock bool:CefStats_IsUiActive(playerid)
{
    return StatsUiOpen[playerid];
}

stock CefStats_CancelShowTimer(playerid)
{
    if (StatsShowTimer[playerid] != -1)
    {
        KillTimer(StatsShowTimer[playerid]);
        StatsShowTimer[playerid] = -1;
    }
}

stock CefStats_SendState(playerid)
{
    if (!Cef_IsBrowserLive(playerid))
        return 0;

    new targetid = StatsUiTarget[playerid];
    if (!IsPlayerConnected(targetid) || !Player[targetid][Logged])
    {
        CefStats_Hide(playerid);
        return 0;
    }

    new payload[768];
    BuildStatsPayload(targetid, payload, sizeof payload);
    CEF_EmitEvent(playerid, BROWSER_UI, "stats:init", CEF_STR(payload));
    return 1;
}

stock CefStats_ShowNow(playerid)
{
    if (!StatsUiOpen[playerid] || StatsUiShown[playerid])
        return 0;

    CefStats_CancelShowTimer(playerid);
    StatsUiShown[playerid] = true;

    Cef_ShowBrowser(playerid, false);
    CEF_ToggleHudComponent(playerid, HUD_COMPONENT_ALL, false);
    return 1;
}

stock CefStats_Open(playerid, targetid)
{
    if (!Player[playerid][Logged])
        return 0;

    if (!IsPlayerConnected(targetid) || !Player[targetid][Logged])
        return 0;

    StatsUiTarget[playerid] = targetid;

    if (StatsUiOpen[playerid])
    {
        CefStats_SendState(playerid);
        return 1;
    }

    if (CefTops_IsUiActive(playerid))
        CefTops_Hide(playerid);

    if (CefBackpack_IsUiActive(playerid))
        CefBackpack_Hide(playerid);

    if (CefClass_IsUiActive(playerid))
        CefClass_ForceHide(playerid);

    if (CefCallingCard_IsMenuActive(playerid))
        CefCallingCard_HideMenu(playerid);

    StatsUiOpen[playerid] = true;
    StatsUiShown[playerid] = false;
    TogglePlayerControllable(playerid, 0);
    CEF_ToggleChatInput(playerid, false);
    Cef_EnsureBrowser(playerid);
    PlayerPlaySound(playerid, 1039, 0.0, 0.0, 0.0);

    if (Cef_IsBrowserLive(playerid))
        CefStats_SendState(playerid);

    CefStats_CancelShowTimer(playerid);
    StatsShowTimer[playerid] = SetTimerEx("CefStats_ShowDeferred", STATS_SHOW_DELAY_MS, false, "i", playerid);
    return 1;
}

stock CefStats_Hide(playerid)
{
    if (!StatsUiOpen[playerid])
        return 0;

    CefStats_CancelShowTimer(playerid);
    StatsUiOpen[playerid] = false;
    StatsUiShown[playerid] = false;
    StatsUiTarget[playerid] = INVALID_PLAYER_ID;

    if (Cef_IsBrowserLive(playerid))
        CEF_EmitEvent(playerid, BROWSER_UI, "stats:close");

    Cef_HideBrowser(playerid, true);
    TogglePlayerControllable(playerid, 1);
    return 1;
}

public CefStats_ShowDeferred(playerid)
{
    StatsShowTimer[playerid] = -1;
    if (!IsPlayerConnected(playerid))
        return 0;

    CefStats_ShowNow(playerid);
    return 1;
}

forward OnCefStatsReady(playerid, browserid);
public OnCefStatsReady(playerid, browserid)
{
    #pragma unused browserid

    if (!StatsUiOpen[playerid])
        return 1;

    CefStats_SendState(playerid);
    CefStats_ShowNow(playerid);
    return 1;
}

forward OnCefStatsClose(playerid, browserid);
public OnCefStatsClose(playerid, browserid)
{
    #pragma unused browserid
    CefStats_Hide(playerid);
    return 1;
}

// Backup close when CEF does not receive Escape (same idea as tops KEY_NO).
hook OnPlayerKeyStateChange(playerid, KEY:newkeys, KEY:oldkeys)
{
    if (!StatsUiOpen[playerid])
        return 1;

    if ((newkeys & KEY_NO) && !(oldkeys & KEY_NO))
    {
        CefStats_Hide(playerid);
        return 1;
    }

    return 1;
}

CMD:stats(playerid, params[])
{
    if (!Player[playerid][Logged])
        return SendWZMessage(playerid, COLOR_CRIMSON, "Debes estar logueado.");

    new targetid = playerid;

    if (!isnull(params))
    {
        if (sscanf(params, "u", targetid))
            return SendWZMessage(playerid, COLOR_CRIMSON, "Uso: /stats [id]");

        if (!IsPlayerConnected(targetid) || targetid == INVALID_PLAYER_ID)
            return SendWZMessage(playerid, COLOR_CRIMSON, "Jugador no conectado o inexistente");

        if (!Player[targetid][Logged])
            return SendWZMessage(playerid, COLOR_CRIMSON, "Ese jugador no esta logueado.");
    }

    CefStats_Open(playerid, targetid);
    return 1;
}
