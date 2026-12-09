#include <pp-hooks>

#define MAX_ROPE_LENGTH 100

enum E_RAPPEL
{
    bool:DoingRapel,
    RapelChopper,
    RapelRopes[MAX_ROPE_LENGTH],
    RapelPoint,
    bool:RapelImmunity,
    Uses
}

new PlayerRappel[MAX_PLAYERS][E_RAPPEL];

// Helper function to get position in front of player
stock GetPosInFrontOfPlayer(playerid, Float:distance, &Float:x, &Float:y, &Float:z)
{
    if (GetPlayerPos(playerid, x, y, z))
    {
        new Float:z_angle;
        GetPlayerFacingAngle(playerid, z_angle);

        x += distance * floatsin(-z_angle, degrees);
        y += distance * floatcos(-z_angle, degrees);

        return 1;
    }
    return 0;
}

// Function to stop rappel and clean up
stock StopRapel(playerid)
{
    if (IsValidDynamicCP(PlayerRappel[playerid][RapelPoint]))
    {
        DestroyDynamicCP(PlayerRappel[playerid][RapelPoint]);
    }
    
    PlayerRappel[playerid][DoingRapel] = false;
    PlayerRappel[playerid][RapelImmunity] = false;
    PlayerRappel[playerid][RapelChopper] = 0;
    
    ClearAnimations(playerid);
    TogglePlayerControllable(playerid, 0);
    TogglePlayerControllable(playerid, 1);
    
    for(new i = 0; i < MAX_ROPE_LENGTH; i++)
    {
        if (IsValidDynamicObject(PlayerRappel[playerid][RapelRopes][i]))
        {
            DestroyDynamicObject(PlayerRappel[playerid][RapelRopes][i]);
            PlayerRappel[playerid][RapelRopes][i] = INVALID_STREAMER_ID;
        }
    }
    
    return 1;
}

// Start rappel function
// Returns: 1 on success, 0 on failure
stock StartRapel(playerid, bool:front=false)
{
    new Float:pl_pos[5];
    
    if (front)
    {
        GetPosInFrontOfPlayer(playerid, 4.0, pl_pos[0], pl_pos[1], pl_pos[2]);
    }
    else
    {
        GetPlayerPos(playerid, pl_pos[0], pl_pos[1], pl_pos[2]);
    }

    CA_FindZ_For2DCoord(pl_pos[0], pl_pos[1], pl_pos[3]);
    pl_pos[4] = floatsub(pl_pos[2], pl_pos[3]);

    if(pl_pos[4] >= MAX_ROPE_LENGTH)
    {
        SendClientMessage(playerid, COLOR_POMEGRANATE, "Esta muy alto para usar la cuerda!");
        return 0;
    }
    
    if(pl_pos[4] <= 2)
    {
        if (front)
        {
            SendClientMessage(playerid, COLOR_POMEGRANATE, "No puedes usar la cuerda aqui, no hay donde caer.");
            return 0;
        }
        else
        {
            RemovePlayerFromVehicle(playerid);
            return 0;
        }
    }

    PlayerRappel[playerid][DoingRapel] = true;
    PlayerRappel[playerid][RapelImmunity] = true;
    PlayerRappel[playerid][RapelPoint] = CreateDynamicCP(pl_pos[0], pl_pos[1], floatsub(pl_pos[3], -2), 4, -1, -1, playerid);
    SetPlayerPos(playerid, pl_pos[0], pl_pos[1], floatsub(pl_pos[2], 2));
    SetPlayerVelocity(playerid, 0, 0, 0);

    for(new rep=0; rep!=10; rep++)
    {
        ApplyAnimation(playerid, "ped", "abseil", 4.0, 0, 0, 0, 1, 0);
    }
    
    for(new cre=0; cre<=floatround(pl_pos[4]); cre++)
    {
        PlayerRappel[playerid][RapelRopes][cre] = CreateDynamicObject(3004, pl_pos[0], pl_pos[1], floatadd(pl_pos[3], cre), 87.640026855469, 342.13500976563, 350.07507324219);
    }
    
    SetTimerEx("RapelSyncAnim", 250, 0, "i", playerid);

    return 1;
}

forward RapelSyncAnim(playerid);
public RapelSyncAnim(playerid)
{
    if(!PlayerRappel[playerid][DoingRapel]) return 0;
    ApplyAnimation(playerid, "ped", "abseil", 4.0, 0, 0, 0, 1, 0);
    SetTimerEx("RapelSyncAnim", 250, 0, "i", playerid);
    return 1;
}

forward DelayRapel(playerid);
public DelayRapel(playerid)
{
    PlayerRappel[playerid][RapelImmunity] = false;
    return 1;
}

// Command /cuerda
CMD:cuerda(playerid)
{
    // Check if player is dying (using weapon-config's s_IsDying if available)
    #if defined _INC_weapon_config
    if (s_IsDying[playerid]) return 1;
    #endif
    
    // Check if player is jailed (if exists in project)
    // Note: Jailed check removed as it doesn't exist in current project structure
    
    // Check combat mode (if exists in project)
    // Note: CombatMode check removed as it doesn't exist in current project structure
    
    if (PlayerRappel[playerid][DoingRapel])
    {
        StopRapel(playerid);
        return 1;
    }
    else
    {
        // Check uses remaining
        if (PlayerRappel[playerid][Uses] <= 0)
        {
            return SendClientMessage(playerid, COLOR_POMEGRANATE, "No tienes usos de cuerda disponibles. Espera a hacer spawn.");
        }
        
        if (GetPlayerState(playerid) == PLAYER_STATE_ONFOOT)
        {
            if (CA_IsPlayerOnSurface(playerid))
            {
                if (StartRapel(playerid, true))
                {
                    PlayerRappel[playerid][Uses]--;
                }
            }
            else
            {
                SendClientMessage(playerid, COLOR_POMEGRANATE, "No puedes usar la cuerda aqui, no estas en una superficie valida.");
            }
        }
        else
        {
            SendClientMessage(playerid, COLOR_POMEGRANATE, "Solo puedes usar la cuerda a pie. Desde vehículos aéreos usa la tecla 2.");
        }
    }

    return 1;
}

// Hook: OnPlayerEnterDynamicCP
hook OnPlayerEnterDynamicCP(playerid, checkpointid)
{
    if (PlayerRappel[playerid][DoingRapel] && PlayerRappel[playerid][RapelPoint] == checkpointid)
    {
        DestroyDynamicCP(PlayerRappel[playerid][RapelPoint]);
        SetTimerEx("DelayRapel", 800, false, "d", playerid);
        PlayerRappel[playerid][DoingRapel] = false;
        PlayerRappel[playerid][RapelChopper] = 0;
        ClearAnimations(playerid);
        TogglePlayerControllable(playerid, 0);
        TogglePlayerControllable(playerid, 1);
        
        for(new i = 0; i < MAX_ROPE_LENGTH; i++)
        {
            if (IsValidDynamicObject(PlayerRappel[playerid][RapelRopes][i]))
            {
                DestroyDynamicObject(PlayerRappel[playerid][RapelRopes][i]);
                PlayerRappel[playerid][RapelRopes][i] = INVALID_STREAMER_ID;
            }
        }
        return 1;
    }

    return 1;
}

// Hook: OnPlayerDisconnect
hook OnPlayerDisconnect(playerid, reason)
{
    for(new i = 0; i < MAX_ROPE_LENGTH; i++)
    {
        if (IsValidDynamicObject(PlayerRappel[playerid][RapelRopes][i]))
        {
            DestroyDynamicObject(PlayerRappel[playerid][RapelRopes][i]);
            PlayerRappel[playerid][RapelRopes][i] = INVALID_STREAMER_ID;
        }
    }
    
    if (IsValidDynamicCP(PlayerRappel[playerid][RapelPoint]))
    {
        DestroyDynamicCP(PlayerRappel[playerid][RapelPoint]);
    }
    
    PlayerRappel[playerid][DoingRapel] = false;
    PlayerRappel[playerid][RapelImmunity] = false;
    PlayerRappel[playerid][RapelChopper] = 0;
    PlayerRappel[playerid][RapelPoint] = INVALID_STREAMER_ID;
    PlayerRappel[playerid][Uses] = 0;
    
    return 1;
}

// Hook: OnPlayerDamage
hook OnPlayerDamage(&playerid, &Float:amount, &issuerid, &WEAPON:weapon, &bodypart)
{
    if (PlayerRappel[playerid][RapelImmunity] && _:weapon == 54)
    {
        return 0;
    }
    return 1;
}

// Hook: OnPlayerConnect
hook OnPlayerConnect(playerid)
{
    PlayerRappel[playerid][DoingRapel] = false;
    PlayerRappel[playerid][RapelChopper] = 0;
    PlayerRappel[playerid][RapelPoint] = INVALID_STREAMER_ID;
    PlayerRappel[playerid][RapelImmunity] = false;
    PlayerRappel[playerid][Uses] = 0;
    
    for(new i = 0; i < MAX_ROPE_LENGTH; i++)
    {
        PlayerRappel[playerid][RapelRopes][i] = INVALID_STREAMER_ID;
    }
    
    return 1;
}

// Hook: OnPlayerDeath
hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    if (PlayerRappel[playerid][DoingRapel])
    {
        StopRapel(playerid);
    }
    return 1;
}

// Hook: OnPlayerSpawn
hook OnPlayerSpawn(playerid)
{
    if (Player[playerid][VIPLevel] >= 1)
    {
        PlayerRappel[playerid][Uses] = 4; // VIP gets 4 uses
    }
    else
    {
        PlayerRappel[playerid][Uses] = 2;
    }
    return 1;
}

// Hook: OnPlayerKeyStateChange
hook OnPlayerKeyStateChange(playerid, KEY:newkeys, KEY:oldkeys)
{
    if(!PlayerRappel[playerid][DoingRapel] && IsPlayerInAnyVehicle(playerid) && newkeys & KEY_SUBMISSION)
    {
        new vehicleid = GetPlayerVehicleID(playerid);
        if (IsAircraft(GetVehicleModel(vehicleid)))
        {
            if (GetPlayerState(playerid) == PLAYER_STATE_DRIVER)
            {
                return 0;
            }
            
            if (PlayerRappel[playerid][Uses] <= 0)
            {
                return SendClientMessage(playerid, COLOR_POMEGRANATE, "No tienes usos de cuerda disponibles. Espera a hacer spawn.");
            }
            
            if (StartRapel(playerid))
            {
                PlayerRappel[playerid][Uses]--;
            }
            return 1;
        }
        else
        {
            SendClientMessage(playerid, COLOR_POMEGRANATE, "Solo puedes usar la cuerda desde vehículos aéreos.");
        }
    }
    return 1;
}

// Hook: OnPlayerEnterVehicle
hook OnPlayerEnterVehicle(playerid, vehicleid, ispassenger)
{
    if (IsAircraft(GetVehicleModel(vehicleid)))
    {
        PlayerRappel[playerid][RapelChopper] = vehicleid;
        if (ispassenger)
        {
            if (PlayerRappel[playerid][DoingRapel])
            {
                StopRapel(playerid);
            }
        }
    }
    return 1;
}

// Hook: OnVehicleDestroy
hook OnVehicleDestroy(vehicleid)
{
    for(new i = 0; i < MAX_PLAYERS; i++)
    {
        if(PlayerRappel[i][RapelChopper] == vehicleid && PlayerRappel[i][DoingRapel])
        {
            if (IsValidDynamicCP(PlayerRappel[i][RapelPoint]))
            {
                DestroyDynamicCP(PlayerRappel[i][RapelPoint]);
            }
            
            PlayerRappel[i][DoingRapel] = false;
            PlayerRappel[i][RapelImmunity] = false;
            ClearAnimations(i);
            TogglePlayerControllable(i, 1);
            
            for(new k = 0; k < MAX_ROPE_LENGTH; k++)
            {
                if (IsValidDynamicObject(PlayerRappel[i][RapelRopes][k]))
                {
                    DestroyDynamicObject(PlayerRappel[i][RapelRopes][k]);
                    PlayerRappel[i][RapelRopes][k] = INVALID_STREAMER_ID;
                }
            }
        }
    }
    return 1;
}

