#include <pp-hooks>

new bool:RandomMode[MAX_PLAYERS];

// forward declaration for boundaries functions
forward RemoveBoundaries(playerid);
forward AssignBoundariesFromActiveBoundary(playerid);

CMD:random(playerid, params[])
{
    if (CallLocalFunction("Story_IsRunning", ""))
        return SendClientMessage(playerid, COLOR_CRIMSON, "No podes entrar en modo random durante el evento.");

    if (RandomMode[playerid] == true)
    {
        SendClientMessage(playerid, COLOR_GREEN, "Has salido de modo random");
        RandomMode[playerid] = false;
        Player[playerid][Class] = CLASS_NONE;
        RemovePlayerFromVehicle(playerid);
        SetPlayerVirtualWorld(playerid, 0);
        
        // ensure spawn info is up to date for current boundary before spawning
        // spawn info should already be updated when boundaries changed, but refresh it to be sure
        if (PlayerClan[playerid][ClanID] > 0)
        {
            // use current spawn coordinates (already updated when boundary changed)
            new Float:x = PlayerClan[playerid][ClanSpawnX];
            new Float:y = PlayerClan[playerid][ClanSpawnY];
            new Float:z = PlayerClan[playerid][ClanSpawnZ];
            new Float:angle = PlayerClan[playerid][ClanSpawnA];
            // update spawn info to ensure correct spawn location
            SetSpawnInfo(playerid, 0, Player[playerid][Skin], x, y, z, angle);
            
            printf("[RANDOM] Updated spawn info for player %d exiting random mode: (%.2f, %.2f, %.2f, %.2f)",
                playerid, x, y, z, angle);
        }
        
        // restore boundaries when exiting random mode
        AssignBoundariesFromActiveBoundary(playerid);
        
        SpawnPlayer(playerid);
    }
    else
    {
        // check if player is in base
        if (PlayerClan[playerid][ClanID] > 0)
        {
            if (IsPlayerInRangeOfPoint(playerid, 100.0, PlayerClan[playerid][ClanSpawnX], PlayerClan[playerid][ClanSpawnY], PlayerClan[playerid][ClanSpawnZ]))
            {
                SendClientMessage(playerid, COLOR_GREEN, "Has entrado en modo random, se quitaran todos los limites");
                RandomMode[playerid] = true;
                
                // remove boundaries when entering random mode
                RemoveBoundaries(playerid);
                
                SetPlayerVirtualWorld(playerid, 777);
            }
            else
            {
                SendClientMessage(playerid, COLOR_CRIMSON, "Debes estar en tu spawn de clan para entrar en modo random");
            }
        }
        else
        {
            if (IsPlayerInRangeOfPoint(playerid, 100.0, 2026.8955, 1007.7667, 10.8203))
            {
                SendClientMessage(playerid, COLOR_GREEN, "Has entrado en modo random, se quitaran todos los limites");
                RandomMode[playerid] = true;
                
                // remove boundaries when entering random mode
                RemoveBoundaries(playerid);
                
                SetPlayerVirtualWorld(playerid, 777);
            }
            else
            {
                SendClientMessage(playerid, COLOR_CRIMSON, "Debes estar en tu spawn para entrar en modo random");
            }
        }
    }
    return 1;
}

hook OnPlayerConnect(playerid)
{
    RandomMode[playerid] = false;
}