#include <pp-hooks>

forward bool:Season_IsActive();
forward OnSeasonStateChanged(seasonid, bool:active);
forward OnSeasonChapterChanged(oldchapterid, newchapterid);
forward OnSeasonCinematicEnd(const code[]);
forward OnSeasonEventReward(playerid, kind);
forward OnSeasonCanonWon(clanid);
forward OnSeasonCanonRunning(running);
forward Manual_Shutdown();
forward Season_OnPlayerLoaded(playerid, accountid, seasonid);
forward Season_LoreNotice(playerid, accountid);

// In-memory season state. Only staff commands change it (see season_state.pwn).
new bool:gSeasonActive = false;
new gSeasonId = 0;
new gSeasonName[64];
new gSeasonStartsAt[16];
new gSeasonEndsAt[16];
new gChapterId = 0;
new gChapterOrder = 0;
new gChapterTotal = 0;
new gChapterTitle[64];
new gChapterBranch[32];
new Float:gSeasonMult = 1.0;

new bool:SeasonPlayerLoaded[MAX_PLAYERS];
new bool:SeasonPlayerLoading[MAX_PLAYERS];
new SeasonPlayerInfluence[MAX_PLAYERS];
new SeasonPassiveToday[MAX_PLAYERS];
new SeasonPassiveDay[MAX_PLAYERS];
new SeasonPlayerPresence[MAX_PLAYERS];

// Public stubs so other modules can hook the season callbacks.
public OnSeasonStateChanged(seasonid, bool:active)
{
    #pragma unused seasonid, active
    return 1;
}

public OnSeasonChapterChanged(oldchapterid, newchapterid)
{
    #pragma unused oldchapterid, newchapterid
    return 1;
}

public OnSeasonCinematicEnd(const code[])
{
    CallLocalFunction("Story_OnCinematicEnd", "s", code);
    return 1;
}

public OnSeasonEventReward(playerid, kind)
{
    #pragma unused playerid, kind
    return 1;
}

public OnSeasonCanonWon(clanid)
{
    #pragma unused clanid
    return 1;
}

public OnSeasonCanonRunning(running)
{
    #pragma unused running
    return 1;
}

stock bool:Season_IsActive()
{
    return gSeasonActive;
}

// Empty when no season is running.
stock Season_GetName(output[], size = sizeof output)
{
    output[0] = EOS;
    if (gSeasonActive)
        strcat(output, gSeasonName, size);
    return 1;
}

stock Season_ResetPlayer(playerid)
{
    SeasonPlayerLoaded[playerid] = false;
    SeasonPlayerLoading[playerid] = false;
    SeasonPlayerInfluence[playerid] = 0;
    SeasonPassiveToday[playerid] = 0;
    SeasonPassiveDay[playerid] = 0;
    SeasonPlayerPresence[playerid] = 0;
    return 1;
}

hook OnPlayerConnect(playerid)
{
    Season_ResetPlayer(playerid);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    Season_ResetPlayer(playerid);
    return 1;
}

// First spawn after login is the earliest point where account and clan ids are loaded.
hook OnPlayerSpawn(playerid)
{
    if (gSeasonActive && Season_IsLogged(playerid)
        && !SeasonPlayerLoaded[playerid] && !SeasonPlayerLoading[playerid])
    {
        Season_LoadPlayer(playerid);
    }
    return 1;
}

stock Season_LoadPlayer(playerid)
{
    new accountid = Season_AccountId(playerid);
    if (!gSeasonActive || accountid <= 0)
        return 0;

    SeasonPlayerLoading[playerid] = true;

    new query[384];
    mysql_format(Connection, query, sizeof query,
        "INSERT INTO `season_player_stats` (`season_id`, `user_id`, `clan_id`, `last_seen`) \
         VALUES (%d, %d, %d, NOW()) \
         ON DUPLICATE KEY UPDATE `clan_id` = VALUES(`clan_id`), `last_seen` = NOW()",
        gSeasonId, accountid, Season_ClanId(playerid));
    mysql_tquery(Connection, query, "", "");

    mysql_format(Connection, query, sizeof query,
        "SELECT `influence`, `passive_today`, \
         IFNULL(DATE_FORMAT(`passive_day`, '%%Y%%m%%d'), '0') AS `pday`, \
         `presence_minutes`, `lore_notified` \
         FROM `season_player_stats` WHERE `season_id` = %d AND `user_id` = %d",
        gSeasonId, accountid);
    mysql_tquery(Connection, query, "Season_OnPlayerLoaded", "iii", playerid, accountid, gSeasonId);
    return 1;
}

public Season_OnPlayerLoaded(playerid, accountid, seasonid)
{
    if (!IsPlayerConnected(playerid) || Season_AccountId(playerid) != accountid)
        return 1;

    SeasonPlayerLoading[playerid] = false;

    if (!gSeasonActive || seasonid != gSeasonId || !cache_num_rows())
        return 1;

    new loreNotified;
    cache_get_value_name_int(0, "influence", SeasonPlayerInfluence[playerid]);
    cache_get_value_name_int(0, "passive_today", SeasonPassiveToday[playerid]);
    cache_get_value_name_int(0, "pday", SeasonPassiveDay[playerid]);
    cache_get_value_name_int(0, "presence_minutes", SeasonPlayerPresence[playerid]);
    cache_get_value_name_int(0, "lore_notified", loreNotified);
    SeasonPlayerLoaded[playerid] = true;

    if (!loreNotified)
    {
        new query[160];
        mysql_format(Connection, query, sizeof query,
            "UPDATE `season_player_stats` SET `lore_notified` = 1 WHERE `season_id` = %d AND `user_id` = %d",
            seasonid, accountid);
        mysql_tquery(Connection, query, "", "");
        SetTimerEx("Season_LoreNotice", SEASON_LORE_NOTICE_DELAY_MS, false, "ii", playerid, accountid);
    }
    return 1;
}

public Season_LoreNotice(playerid, accountid)
{
    if (!IsPlayerConnected(playerid) || Season_AccountId(playerid) != accountid || !gSeasonActive)
        return 0;

    new line[144];
    format(line, sizeof line, "Temporada \"%s\" en curso. Hay documentos nuevos en el expediente inicial.", gSeasonName);
    Odi_Msg(playerid, line);
    Odi_Msg(playerid, "Abri la terminal con /odi.");
    return 1;
}

stock Season_LoadConnectedPlayers()
{
    foreach (new i : Player)
    {
        if (Season_IsLogged(i) && !SeasonPlayerLoaded[i] && !SeasonPlayerLoading[i])
            Season_LoadPlayer(i);
    }
    return 1;
}

stock Season_ClearPlayers()
{
    for (new i = 0; i < MAX_PLAYERS; i++)
        Season_ResetPlayer(i);
    return 1;
}
