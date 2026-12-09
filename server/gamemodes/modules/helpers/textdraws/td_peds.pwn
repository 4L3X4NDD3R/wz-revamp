#include <pp-hooks>

// Textdraws for showing streamed players and vehicles count (separated for proper alignment)
new PlayerText:TD_StreamedPlayers[MAX_PLAYERS];
new PlayerText:TD_StreamedVehicles[MAX_PLAYERS];

hook OnPlayerConnect(playerid)
{
    // Create two separate textdraws at bottom right, above progress bar
    // Progress bar is at Y=443.0, moved up a bit and more to the right
    // Both use same X position for perfect alignment
    
    // Players count textdraw (top line)
    TD_StreamedPlayers[playerid] = CreatePlayerTextDraw(playerid, 630.000000, 405.000000, "P: 0");
    PlayerTextDrawFont(playerid, TD_StreamedPlayers[playerid], 1);
    PlayerTextDrawLetterSize(playerid, TD_StreamedPlayers[playerid], 0.250000, 1.000000);
    PlayerTextDrawTextSize(playerid, TD_StreamedPlayers[playerid], 640.000000, 0.000000);
    PlayerTextDrawSetOutline(playerid, TD_StreamedPlayers[playerid], 1);
    PlayerTextDrawSetShadow(playerid, TD_StreamedPlayers[playerid], 0);
    PlayerTextDrawAlignment(playerid, TD_StreamedPlayers[playerid], 3); // Right alignment
    PlayerTextDrawColor(playerid, TD_StreamedPlayers[playerid], -1);
    PlayerTextDrawBackgroundColor(playerid, TD_StreamedPlayers[playerid], 255);
    PlayerTextDrawBoxColor(playerid, TD_StreamedPlayers[playerid], 50);
    PlayerTextDrawUseBox(playerid, TD_StreamedPlayers[playerid], 0);
    PlayerTextDrawSetProportional(playerid, TD_StreamedPlayers[playerid], 1);
    PlayerTextDrawSetSelectable(playerid, TD_StreamedPlayers[playerid], 0);
    
    // Vehicles count textdraw (bottom line)
    TD_StreamedVehicles[playerid] = CreatePlayerTextDraw(playerid, 630.000000, 415.000000, "V: 0");
    PlayerTextDrawFont(playerid, TD_StreamedVehicles[playerid], 1);
    PlayerTextDrawLetterSize(playerid, TD_StreamedVehicles[playerid], 0.250000, 1.000000);
    PlayerTextDrawTextSize(playerid, TD_StreamedVehicles[playerid], 640.000000, 0.000000);
    PlayerTextDrawSetOutline(playerid, TD_StreamedVehicles[playerid], 1);
    PlayerTextDrawSetShadow(playerid, TD_StreamedVehicles[playerid], 0);
    PlayerTextDrawAlignment(playerid, TD_StreamedVehicles[playerid], 3); // Right alignment
    PlayerTextDrawColor(playerid, TD_StreamedVehicles[playerid], -1);
    PlayerTextDrawBackgroundColor(playerid, TD_StreamedVehicles[playerid], 255);
    PlayerTextDrawBoxColor(playerid, TD_StreamedVehicles[playerid], 50);
    PlayerTextDrawUseBox(playerid, TD_StreamedVehicles[playerid], 0);
    PlayerTextDrawSetProportional(playerid, TD_StreamedVehicles[playerid], 1);
    PlayerTextDrawSetSelectable(playerid, TD_StreamedVehicles[playerid], 0);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    PlayerTextDrawDestroy(playerid, TD_StreamedPlayers[playerid]);
    PlayerTextDrawDestroy(playerid, TD_StreamedVehicles[playerid]);
    return 1;
}

