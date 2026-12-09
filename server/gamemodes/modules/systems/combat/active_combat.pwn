#include <pp-hooks>

#define ACTIVE_COMBAT_MIN_PLAYERS  5

static bool:ActiveCombat;
static bool:ActiveCombatLocked;

stock bool:IsActiveCombat()
{
    return ActiveCombat;
}

stock bool:CanAwardCombatRewards(playerid)
{
    if (!IsPlayerConnected(playerid))
        return false;

    return IsActiveCombat() && !RandomMode[playerid];
}

stock SetActiveCombat(bool:enable)
{
    ActiveCombatLocked = true;
    ActiveCombat = enable;
    return 1;
}

stock RefreshActiveCombat()
{
    if (ActiveCombatLocked)
        return 1;

    ActiveCombat = (GetActiveCombatPlayers() >= ACTIVE_COMBAT_MIN_PLAYERS);
    return 1;
}

stock GetActiveCombatPlayers()
{
    new count;
    foreach (new i : Player)
        count++;
    return count;
}

hook OnGameModeInit()
{
    ActiveCombat = false;
    ActiveCombatLocked = false;
    RefreshActiveCombat();
    return 1;
}

hook OnPlayerConnect(playerid)
{
    RefreshActiveCombat();
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    // Defer one tick so the player is removed from the Player iterator
    SetTimer("OnActiveCombatPlayerLeft", 0, false);
    return 1;
}

forward OnActiveCombatPlayerLeft();
public OnActiveCombatPlayerLeft()
{
    RefreshActiveCombat();
}
