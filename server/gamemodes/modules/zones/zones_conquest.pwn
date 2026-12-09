#include <pp-hooks>

// ConquestsEnabled is declared in gm.pwn (included before this file)

// Check player count and automatically enable/disable conquests
forward CheckAndUpdateConquestsStatus();
public CheckAndUpdateConquestsStatus()
{
    new onlineCount = 0;
    foreach (new id : Player)
    {
        if (IsPlayerConnected(id))
            ++onlineCount;
    }
    
    if (onlineCount >= ZCAP_MIN_ONLINE)
    {
        if (!ConquestsEnabled)
        {
            ConquestsEnabled = true;
            format(szString, sizeof(szString),
                   "Las conquistas de zonas han sido habilitadas automaticamente (%d jugadores en linea).",
                   onlineCount);
            SendClientMessageToAll(COLOR_GREEN, szString);
            printf("[ZONES] Conquests automatically enabled: %d players online", onlineCount);
        }
    }
    else
    {
        if (ConquestsEnabled)
        {
            ConquestsEnabled = false;
            format(szString, sizeof(szString),
                   "Las conquistas de zonas han sido deshabilitadas automaticamente (se necesitan al menos %d jugadores).",
                   ZCAP_MIN_ONLINE);
            SendClientMessageToAll(COLOR_CRIMSON, szString);
            printf("[ZONES] Conquests automatically disabled: %d players online (minimum: %d)", onlineCount, ZCAP_MIN_ONLINE);
        }
    }
}

hook OnGameModeInit()
{
    // Check initial conquests status after a delay (to ensure all systems are initialized)
    SetTimer("CheckAndUpdateConquestsStatus", 2000, false);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    // Check and update conquests status when player connects
    // Use a small delay to ensure player count is accurate
    SetTimer("CheckAndUpdateConquestsStatus", 1000, false);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    // Check and update conquests status when player disconnects
    // Use a small delay to ensure player count is accurate
    SetTimer("CheckAndUpdateConquestsStatus", 500, false);
    return 1;
}

