#include <Pawn.RakNet>

#define VEHICLE_RHINO       432
#define RHINO_RELOAD_TIME   5000

// Separate const so Pawn.RakNet registers a second handler for packet ID 200
const RHINO_SYNC_PACKET = 200;

new LastRhinoShot[MAX_PLAYERS];
new LastRhinoValidShotTime[MAX_PLAYERS];
new RhinoCallbackTime[MAX_PLAYERS];

IPacket:RHINO_SYNC_PACKET(playerid, BitStream:bs)
{
    new inCarData[PR_InCarSync];

    BS_IgnoreBits(bs, 8);
    BS_ReadInCarSync(bs, inCarData);

    if (GetVehicleModel(inCarData[PR_vehicleId]) != VEHICLE_RHINO)
        return 1;

    if (!(inCarData[PR_keys] & KEY_FIRE))
        return 1;

    new currentTime        = GetTickCount();
    new timeSinceLastShot  = currentTime - LastRhinoShot[playerid];
    new timeSinceLastValid = currentTime - LastRhinoValidShotTime[playerid];

    // Duplicate packet from the same key press (within 200ms) - block it
    if (LastRhinoValidShotTime[playerid] != 0 && timeSinceLastValid < 200)
    {
        inCarData[PR_keys] &= ~KEY_FIRE;
        BS_SetWriteOffset(bs, 8);
        BS_WriteInCarSync(bs, inCarData);
        return 1;
    }

    // Cannon on cooldown
    if (LastRhinoShot[playerid] != 0 && timeSinceLastShot < RHINO_RELOAD_TIME)
    {
        inCarData[PR_keys] &= ~KEY_FIRE;
        BS_SetWriteOffset(bs, 8);
        BS_WriteInCarSync(bs, inCarData);
        WzHudBlockedKind[playerid] = 2;
        WzHudBlockedAt[playerid] = currentTime;

        if (RhinoCallbackTime[playerid] == 0 || currentTime - RhinoCallbackTime[playerid] > 750)
        {
            OnPlayerRhinoReloading(playerid, timeSinceLastShot);
            RhinoCallbackTime[playerid] = currentTime;
        }
    }
    else
    {
        LastRhinoShot[playerid]       = currentTime;
        LastRhinoValidShotTime[playerid] = currentTime;
        // The HUD shows the reload (hud_cef.pwn): arrays only inside a packet handler.
        WzHudShotAt[playerid][1] = currentTime;
        WzHudShotTotal[playerid][1] = RHINO_RELOAD_TIME;
    }

    return 1;
}

forward OnPlayerRhinoReloading(playerid, timeSinceLastShot);
public OnPlayerRhinoReloading(playerid, timeSinceLastShot)
{
    new timeRemaining = (RHINO_RELOAD_TIME - timeSinceLastShot) / 1000;
    if (timeRemaining < 1) timeRemaining = 1;

    format(szString, sizeof szString,
           "Canon recargando... Espera %d segundo%s antes de disparar nuevamente.",
           timeRemaining, (timeRemaining == 1) ? "" : "s");
    SendClientMessage(playerid, 0xFFAA00FF, szString);
    return 1;
}
