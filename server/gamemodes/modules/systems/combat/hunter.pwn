#include <pp-hooks>

#include <Pawn.RakNet>

const VEHICLE_SYNC = 200;
#define VEHICLE_HUNTER      425
#define MIN_MISSILE_HEIGHT  30.0
#define MIN_MINIGUN_HEIGHT  30.0
#define MISSILE_RELOAD_TIME 3000

new playerInHunter[MAX_PLAYERS];
new CallbackTime[MAX_PLAYERS];
new LastMissileShot[MAX_PLAYERS];
new LastValidShotTime[MAX_PLAYERS];

static const DetectedModels[] =
{
    425 // Hunter
};

IPacket:VEHICLE_SYNC(playerid, BitStream:bs)
{
    new inCarData[PR_InCarSync];

    BS_IgnoreBits(bs, 8);
    BS_ReadInCarSync(bs, inCarData);
    
    new modelid = GetVehicleModel(inCarData[PR_vehicleId]);

    // Check if vehicle is in the detected models list
    new bool:isDetectedModel = false;
    for(new i; i != sizeof(DetectedModels); i++)
    {
        if(modelid == DetectedModels[i])
        {
            isDetectedModel = true;
            break;
        }
    }
    
    // If not a detected model, allow the packet to pass through
    if(!isDetectedModel)
    {
        return 1;
    }
    
    // Calculate height above ground using vehicle position from packet
    new Float:height;
    new Float:groundZ;
    CA_FindZ_For2DCoord(inCarData[PR_position][0], inCarData[PR_position][1], groundZ);
    height = inCarData[PR_position][2] - groundZ;
    
    new currentTime = GetTickCount();
    
    if(inCarData[PR_keys] & KEY_FIRE)
    {
        if(modelid == VEHICLE_HUNTER)
        {
            new timeSinceLastShot = currentTime - LastMissileShot[playerid];
            new timeSinceLastValidShot = currentTime - LastValidShotTime[playerid];
            
            // Check if this is a duplicate packet from the same key press (within 200ms)
            // This prevents counting multiple packets from a single key press as multiple shots
            if(LastValidShotTime[playerid] != 0 && timeSinceLastValidShot < 200)
            {
                // This is a duplicate packet from the same key press - block it
                inCarData[PR_keys] &= ~KEY_FIRE;
                BS_SetWriteOffset(bs, 8);
                BS_WriteInCarSync(bs, inCarData);
                return 1;
            }
            
            // Check if missile is on cooldown/reload
            if(LastMissileShot[playerid] != 0 && timeSinceLastShot < MISSILE_RELOAD_TIME)
            {
                // Remove fire key from packet to prevent missile launch (reloading)
                inCarData[PR_keys] &= ~KEY_FIRE;
                WzHudBlockedKind[playerid] = 2;
                WzHudBlockedAt[playerid] = currentTime;

                BS_SetWriteOffset(bs, 8);
                BS_WriteInCarSync(bs, inCarData);
                
                // Prevent spam messages (show message at most once per 750ms)
                if(CallbackTime[playerid] == 0 || currentTime - CallbackTime[playerid] > 750)
                {
                    OnPlayerMissileReloading(playerid, timeSinceLastShot);
                    CallbackTime[playerid] = currentTime;
                }
            }
            // Check if height is valid for missile launch
            else if (height < MIN_MISSILE_HEIGHT)
            {
                // Remove fire key from packet to prevent missile launch (too low)
                inCarData[PR_keys] &= ~KEY_FIRE;
                WzHudBlockedKind[playerid] = 1;
                WzHudBlockedMin[playerid] = floatround(MIN_MISSILE_HEIGHT);
                WzHudBlockedAt[playerid] = currentTime;

                BS_SetWriteOffset(bs, 8);
                BS_WriteInCarSync(bs, inCarData);
                
                // Prevent spam messages (show message at most once per 750ms)
                if(CallbackTime[playerid] == 0 || currentTime - CallbackTime[playerid] > 750)
                {
                    OnPlayerFiresMissileTooLow(playerid);
                    CallbackTime[playerid] = currentTime;
                }
            }
            else
            {
                // Valid shot - allow it and set reload timer
                LastMissileShot[playerid] = currentTime;
                LastValidShotTime[playerid] = currentTime; // Mark this as a valid shot attempt
                // The HUD shows the reload (hud_cef.pwn): arrays only inside a packet handler.
                WzHudShotAt[playerid][0] = currentTime;
                WzHudShotTotal[playerid][0] = MISSILE_RELOAD_TIME;
            }
        }
    }
    
    // Check if action key is pressed (KEY_ACTION is for minigun)
    if(inCarData[PR_keys] & KEY_ACTION && modelid == VEHICLE_HUNTER)
    {
        // Check if height is valid for minigun
        if(height < MIN_MINIGUN_HEIGHT)
        {
            // Remove action key from packet to prevent minigun fire (too low)
            inCarData[PR_keys] &= ~KEY_ACTION;
            WzHudBlockedKind[playerid] = 1;
            WzHudBlockedMin[playerid] = floatround(MIN_MINIGUN_HEIGHT);
            WzHudBlockedAt[playerid] = currentTime;

            BS_SetWriteOffset(bs, 8);
            BS_WriteInCarSync(bs, inCarData);
            
            // Prevent spam messages (show message at most once per 750ms)
            if(CallbackTime[playerid] == 0 || currentTime - CallbackTime[playerid] > 750)
            {
                OnPlayerFiresMinigunTooLow(playerid);
                CallbackTime[playerid] = currentTime;
            }
        }
    }

    return 1;
}

forward OnPlayerFiresMissileTooLow(playerid);
public OnPlayerFiresMissileTooLow(playerid)
{
    new Float:pos[3], Float:groundZ, Float:height;
    GetPlayerPos(playerid, pos[0], pos[1], pos[2]);
    CA_FindZ_For2DCoord(pos[0], pos[1], groundZ);
    height = pos[2] - groundZ;
    
    format(szString, sizeof szString,
           "Debes estar a al menos %.0f metros de altura para lanzar misiles. Altura actual: %.1f m",
           MIN_MISSILE_HEIGHT, height);
    SendClientMessage(playerid, 0xFF0000FF, szString);
    return 1;
}

forward OnPlayerFiresMinigunTooLow(playerid);
public OnPlayerFiresMinigunTooLow(playerid)
{
    new Float:pos[3], Float:groundZ, Float:height;
    GetPlayerPos(playerid, pos[0], pos[1], pos[2]);
    CA_FindZ_For2DCoord(pos[0], pos[1], groundZ);
    height = pos[2] - groundZ;
    
    format(szString, sizeof szString,
           "Debes estar a al menos %.0f metros de altura para usar la minigun. Altura actual: %.1f m",
           MIN_MINIGUN_HEIGHT, height);
    SendClientMessage(playerid, 0xFF0000FF, szString);
    return 1;
}

forward OnPlayerMissileReloading(playerid, timeSinceLastShot);
public OnPlayerMissileReloading(playerid, timeSinceLastShot)
{
    new timeRemaining = (MISSILE_RELOAD_TIME - timeSinceLastShot) / 1000;
    if(timeRemaining < 1) timeRemaining = 1;
    
    format(szString, sizeof szString,
           "Misil recargando... Espera %d segundo%s antes de disparar nuevamente.",
           timeRemaining, (timeRemaining == 1) ? "" : "s");
    SendClientMessage(playerid, 0xFFAA00FF, szString);
    return 1;
}

hook OnIncomingPacket(playerid, packetid, BitStream:bs)
{
    // Existing Hunter exit prevention code
    if (playerInHunter[playerid] != INVALID_VEHICLE_ID && (packetid == 209 || packetid == 209))
    {
        if (IsValidVehicle(playerInHunter[playerid]) && GetVehicleModel(playerInHunter[playerid]) == 425 && GetPlayerState(playerid) != PLAYER_STATE_DRIVER)
        {
            SendClientMessage(playerid, -1, "No puedes bajarte de un Hunter en movimiento.");
            PutPlayerInVehicle(playerid, playerInHunter[playerid], 0);
            return 0;
        }
    }
    return 1;
}

stock LimpiarHunter(playerid)
{
    playerInHunter[playerid] = INVALID_VEHICLE_ID;
    return 1;
}

hook OnPlayerExitVehicle(playerid, vehicleid)
{
    if (GetVehicleModel(vehicleid) == 425)
    {
        new Float:speed, Float:pos[3];
        GetVehicleVelocity(vehicleid, pos[0], pos[1], pos[2]);
        speed = floatsqroot(pos[0] * pos[0] + pos[1] * pos[1] + pos[2] * pos[2]);
        if (speed > 1)
        {
            playerInHunter[playerid] = vehicleid;
        }
        else
        {
            playerInHunter[playerid] = INVALID_VEHICLE_ID;
        }
    }
    else
    {
        playerInHunter[playerid] = INVALID_VEHICLE_ID;
    }
    return 1;
}