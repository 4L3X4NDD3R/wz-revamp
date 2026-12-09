#include <pp-hooks>

#define AFK_TABOUT_SECS   (10)
#define AFK_IDLE_SECS     (180)  // 3 minutes without move/keys
#define AFK_MOVE_EPS      (1.0)
#define AFK_CHECK_MS      (5000)
#define PLAYTIME_COMMIT_MS (60000)

new bool:PlaytimeAfk[MAX_PLAYERS];
new PlaytimeAccumStart[MAX_PLAYERS];
new PlaytimeLastUpdate[MAX_PLAYERS];
new PlaytimeLastActivity[MAX_PLAYERS];
new Float:PlaytimeLastX[MAX_PLAYERS];
new Float:PlaytimeLastY[MAX_PLAYERS];
new Float:PlaytimeLastZ[MAX_PLAYERS];

stock bool:IsPlayerPlaytimeAfk(playerid)
{
    return PlaytimeAfk[playerid];
}

stock GetPlayerPlaytime(playerid)
{
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged])
        return 0;

    if (PlaytimeAfk[playerid])
        return Player[playerid][Playtime];

    new elapsed = gettime() - PlaytimeAccumStart[playerid];
    if (elapsed < 0)
        elapsed = 0;

    return Player[playerid][Playtime] + elapsed;
}

stock CommitPlayerPlaytime(playerid)
{
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged])
        return 0;

    Player[playerid][Playtime] = GetPlayerPlaytime(playerid);

    if (!PlaytimeAfk[playerid])
        PlaytimeAccumStart[playerid] = gettime();

    new name[MAX_PLAYER_NAME];
    GetAccountName(playerid, name, sizeof name);
    UpdateTopEntry(TOP_PLAYTIME, name, Player[playerid][Playtime]);
    CallingCards_TryUnlockAll(playerid);
    return 1;
}

stock InitPlaytimeSession(playerid)
{
    if (!IsPlayerConnected(playerid))
        return 0;

    new now = gettime();
    PlaytimeAfk[playerid] = false;
    PlaytimeAccumStart[playerid] = now;
    PlaytimeLastUpdate[playerid] = now;
    PlaytimeLastActivity[playerid] = now;
    GetPlayerPos(playerid, PlaytimeLastX[playerid], PlaytimeLastY[playerid], PlaytimeLastZ[playerid]);
    return 1;
}

stock EnterPlaytimeAfk(playerid)
{
    if (!Player[playerid][Logged] || PlaytimeAfk[playerid])
        return 0;

    // Freeze accumulated time at the moment AFK starts (grace period already counted).
    CommitPlayerPlaytime(playerid);
    PlaytimeAfk[playerid] = true;
    return 1;
}

stock MarkPlayerActivity(playerid)
{
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged])
        return 0;

    PlaytimeLastActivity[playerid] = gettime();
    GetPlayerPos(playerid, PlaytimeLastX[playerid], PlaytimeLastY[playerid], PlaytimeLastZ[playerid]);

    if (PlaytimeAfk[playerid])
    {
        PlaytimeAfk[playerid] = false;
        PlaytimeAccumStart[playerid] = gettime();
    }
    return 1;
}

stock ResetPlaytimeTracking(playerid)
{
    PlaytimeAfk[playerid] = false;
    PlaytimeAccumStart[playerid] = 0;
    PlaytimeLastUpdate[playerid] = 0;
    PlaytimeLastActivity[playerid] = 0;
    PlaytimeLastX[playerid] = 0.0;
    PlaytimeLastY[playerid] = 0.0;
    PlaytimeLastZ[playerid] = 0.0;
    return 1;
}

hook OnGameModeInit()
{
    SetTimer("PlaytimeAfkCheck", AFK_CHECK_MS, true);
    SetTimer("PlaytimeCommitTick", PLAYTIME_COMMIT_MS, true);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    ResetPlaytimeTracking(playerid);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    ResetPlaytimeTracking(playerid);
    return 1;
}

hook OnPlayerUpdate(playerid)
{
    if (!Player[playerid][Logged])
        return 1;

    PlaytimeLastUpdate[playerid] = gettime();
    GetPlayerPos(playerid, PlaytimeLastX[playerid], PlaytimeLastY[playerid], PlaytimeLastZ[playerid]);

    // Fresh client updates while marked AFK for tab-out: leave AFK only with real activity.
    // Tab-out resume requires keys/move via MarkPlayerActivity or idle-move check.
    return 1;
}

hook OnPlayerKeyStateChange(playerid, KEY:newkeys, KEY:oldkeys)
{
    #pragma unused newkeys
    #pragma unused oldkeys

    if (Player[playerid][Logged])
        MarkPlayerActivity(playerid);
    return 1;
}

// Called from WzChat_ProcessText (chat_cef.pwn).
stock Playtime_OnText(playerid, text[])
{
    #pragma unused text

    if (Player[playerid][Logged])
        MarkPlayerActivity(playerid);
    return 1;
}

forward PlaytimeAfkCheck();
public PlaytimeAfkCheck()
{
    new now = gettime();

    foreach (new playerid : Player)
    {
        if (!Player[playerid][Logged])
            continue;

        // Type 1: tab-out - no OnPlayerUpdate for AFK_TABOUT_SECS
        if (!PlaytimeAfk[playerid] && (now - PlaytimeLastUpdate[playerid]) >= AFK_TABOUT_SECS)
        {
            EnterPlaytimeAfk(playerid);
            continue;
        }

        new Float:x, Float:y, Float:z;
        GetPlayerPos(playerid, x, y, z);

        new Float:dx = x - PlaytimeLastX[playerid];
        new Float:dy = y - PlaytimeLastY[playerid];
        new Float:dz = z - PlaytimeLastZ[playerid];
        new Float:distSq = (dx * dx) + (dy * dy) + (dz * dz);

        if (distSq > (AFK_MOVE_EPS * AFK_MOVE_EPS))
        {
            MarkPlayerActivity(playerid);
            continue;
        }

        // Type 2: idle - same spot and no keys/chat for 3 minutes
        if (!PlaytimeAfk[playerid] && (now - PlaytimeLastActivity[playerid]) >= AFK_IDLE_SECS)
        {
            EnterPlaytimeAfk(playerid);
        }
    }
    return 1;
}

forward PlaytimeCommitTick();
public PlaytimeCommitTick()
{
    foreach (new playerid : Player)
    {
        if (!Player[playerid][Logged])
            continue;

        CommitPlayerPlaytime(playerid);
    }
    return 1;
}
