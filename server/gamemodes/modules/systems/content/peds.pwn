#include <pp-hooks>

// Counters for streamed players and vehicles per player
new StreamedPlayers[MAX_PLAYERS];
new StreamedVehicles[MAX_PLAYERS];

// Forward declaration
forward UpdatePedsTextDraw(playerid);

// TD_StreamedPlayers and TD_StreamedVehicles are defined in td_peds.pwn (included before this file in gm.pwn)

// Initialize counters on player connect
hook OnPlayerConnect(playerid)
{
    StreamedPlayers[playerid] = 0;
    StreamedVehicles[playerid] = 0;
    return 1;
}

// Clean up on disconnect
hook OnPlayerDisconnect(playerid, reason)
{
    StreamedPlayers[playerid] = 0;
    StreamedVehicles[playerid] = 0;
    return 1;
}

// Handle player stream in
hook OnPlayerStreamIn(playerid, forplayerid)
{
    // Don't count the same player
    if (playerid != forplayerid)
    {
        StreamedPlayers[forplayerid]++;
        UpdatePedsTextDraw(forplayerid);
    }
    return 1;
}

// Handle player stream out
hook OnPlayerStreamOut(playerid, forplayerid)
{
    // Don't count the same player
    if (playerid != forplayerid)
    {
        if (StreamedPlayers[forplayerid] > 0)
        {
            StreamedPlayers[forplayerid]--;
        }
        UpdatePedsTextDraw(forplayerid);
    }
    return 1;
}

// Handle vehicle stream in
hook OnVehicleStreamIn(vehicleid, forplayerid)
{
    StreamedVehicles[forplayerid]++;
    UpdatePedsTextDraw(forplayerid);
    return 1;
}

// Handle vehicle stream out
hook OnVehicleStreamOut(vehicleid, forplayerid)
{
    if (StreamedVehicles[forplayerid] > 0)
    {
        StreamedVehicles[forplayerid]--;
    }
    UpdatePedsTextDraw(forplayerid);
    return 1;
}

// Update textdraws with current counts
public UpdatePedsTextDraw(playerid)
{
    if (!IsPlayerConnected(playerid))
        return;

    new str[16];
    
    // Update players count textdraw
    format(str, sizeof(str), "P: %d", StreamedPlayers[playerid]);
    PlayerTextDrawSetString(playerid, TD_StreamedPlayers[playerid], str);
    PlayerTextDrawShow(playerid, TD_StreamedPlayers[playerid]);
    
    // Update vehicles count textdraw
    format(str, sizeof(str), "V: %d", StreamedVehicles[playerid]);
    PlayerTextDrawSetString(playerid, TD_StreamedVehicles[playerid], str);
    PlayerTextDrawShow(playerid, TD_StreamedVehicles[playerid]);
}

// Show textdraw when player spawns
hook OnPlayerSpawn(playerid)
{
    UpdatePedsTextDraw(playerid);
    return 1;
}

