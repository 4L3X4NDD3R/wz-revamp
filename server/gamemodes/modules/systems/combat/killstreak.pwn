#include <pp-hooks>

#define KILLSTREAK_MILESTONE       5
#define KILLSTREAK_BASE_SCORE      1
#define KILLSTREAK_BASE_MONEY      100
#define KILLSTREAK_SHUTDOWN_MIN    5

static PlayerKillStreak[MAX_PLAYERS];

stock GetKillStreak(playerid)
{
    if (!IsPlayerConnected(playerid))
        return 0;

    return PlayerKillStreak[playerid];
}

stock ResetKillStreak(playerid)
{
    if (playerid < 0 || playerid >= MAX_PLAYERS)
        return 0;

    PlayerKillStreak[playerid] = 0;
    return 1;
}

static stock AnnounceKillStreak(playerid, streak)
{
    new name[MAX_PLAYER_NAME];
    GetPlayerName(playerid, name, sizeof(name));
    format(szString, sizeof(szString), "%s esta en una killstreak de %d", name, streak);
    SendClientMessageToAll(COLOR_CRIMSON, szString);
}

static stock AnnounceKillStreakShutdown(killerid, victimid, streak)
{
    new killerName[MAX_PLAYER_NAME], victimName[MAX_PLAYER_NAME];
    GetPlayerName(killerid, killerName, sizeof(killerName));
    GetPlayerName(victimid, victimName, sizeof(victimName));
    format(szString, sizeof(szString), "%s mato a %s acabando su racha de %d", killerName, victimName, streak);
    SendClientMessageToAll(COLOR_CRIMSON, szString);
}

stock ProcessKillStreak(killerid, victimid, &scoreReward, &moneyReward)
{
    new victimStreak = GetKillStreak(victimid);

    scoreReward = KILLSTREAK_BASE_SCORE + (victimStreak / KILLSTREAK_MILESTONE);
    moneyReward = KILLSTREAK_BASE_MONEY * scoreReward;

    if (victimStreak >= KILLSTREAK_SHUTDOWN_MIN)
        AnnounceKillStreakShutdown(killerid, victimid, victimStreak);

    ResetKillStreak(victimid);

    PlayerKillStreak[killerid]++;
    new killerStreak = PlayerKillStreak[killerid];

    if (killerStreak > Player[killerid][BestKillStreak])
        Player[killerid][BestKillStreak] = killerStreak;

    if (killerStreak >= KILLSTREAK_MILESTONE && (killerStreak % KILLSTREAK_MILESTONE) == 0)
        AnnounceKillStreak(killerid, killerStreak);

    CallingCards_TryUnlockAll(killerid);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    ResetKillStreak(playerid);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    ResetKillStreak(playerid);
    return 1;
}
