#include <pp-hooks>

// Carry: one object. Death drops it. Delivering it at the drop point wins.
// Convoy starts as a truck and becomes a crate if the truck is destroyed.

#define STORY_CRATE_MODEL               (1431)
#define STORY_TRUCK_MODEL               (428)

stock StoryCarry_DestroyObject()
{
    if (gStoryObject != -1 && IsValidDynamicObject(gStoryObject))
        DestroyDynamicObject(gStoryObject);
    gStoryObject = -1;
    gStoryCarrier = INVALID_PLAYER_ID;
    return 1;
}

stock StoryCarry_SpawnCrate(Float:x, Float:y, Float:z)
{
    StoryCarry_DestroyObject();
    gStoryObject = _:CreateDynamicObject(STORY_CRATE_MODEL, x, y, z - 0.4, 0.0, 0.0, 0.0, gStoryObjWorld, gStoryObjInterior);
    gStoryCarrier = INVALID_PLAYER_ID;
    return 1;
}

public StoryCarry_Start()
{
    gStoryCarrier = INVALID_PLAYER_ID;
    if (!strcmp(gStoryCode[gStoryIndex], "convoy", true))
    {
        gStoryTruck = CreateVehicle(STORY_TRUCK_MODEL, gStoryObjX, gStoryObjY, gStoryObjZ, gStoryObjA, 1, 1, -1);
        SetVehicleHealth(gStoryTruck, 2500.0);
        printf("[story] convoy truck %d", gStoryTruck);
        return 1;
    }
    StoryCarry_SpawnCrate(gStoryObjX, gStoryObjY, gStoryObjZ);
    return 1;
}

public StoryCarry_Stop()
{
    StoryCarry_DestroyObject();
    if (gStoryTruck != 0)
    {
        DestroyVehicle(gStoryTruck);
        gStoryTruck = 0;
    }
    return 1;
}

stock StoryCarry_DropAt(playerid)
{
    new Float:x = gStoryObjX, Float:y = gStoryObjY, Float:z = gStoryObjZ;
    if (IsPlayerConnected(playerid))
        GetPlayerPos(playerid, x, y, z);
    if (z < 0.0)
        return Story_NoWinner("El objetivo se perdio. No hay ganador.");
    StoryCarry_SpawnCrate(x, y, z);
    return 1;
}

stock StoryCarry_TryPickup(playerid)
{
    if (gStoryCarrier != INVALID_PLAYER_ID || gStoryObject == -1)
        return 0;
    if (!Season_IsLogged(playerid) || Season_ClanId(playerid) <= 0)
        return 0;
    if (IsPlayerInAnyVehicle(playerid))
        return 0;
    if (GetPlayerInterior(playerid) != gStoryObjInterior || GetPlayerVirtualWorld(playerid) != gStoryObjWorld)
        return 0;
    if (!IsPlayerInRangeOfPoint(playerid, STORY_PICKUP_DIST, gStoryObjX, gStoryObjY, gStoryObjZ))
        return 0;

    gStoryCarrier = playerid;
    AttachDynamicObjectToPlayer(gStoryObject, playerid, 0.0, 0.45, 0.2, 0.0, 0.0, 0.0);
    Season_Msg(playerid, "Tenes el objetivo. Llevalo al punto de entrega.");
    return 1;
}

stock StoryCarry_TryDeliver(playerid)
{
    if (gStoryCarrier != playerid || !gStoryHasDrop)
        return 0;
    if (GetPlayerInterior(playerid) != gStoryDropInterior || GetPlayerVirtualWorld(playerid) != gStoryDropWorld)
        return 0;
    if (!IsPlayerInRangeOfPoint(playerid, STORY_DROP_DIST, gStoryDropX, gStoryDropY, gStoryDropZ))
        return 0;
    return Story_Win(Season_ClanId(playerid));
}

public StoryCarry_Tick()
{
    if (gStoryTruck != 0)
    {
        foreach (new i : Player)
        {
            if (!Season_IsLogged(i) || Season_ClanId(i) <= 0)
                continue;
            if (GetPlayerVehicleID(i) != gStoryTruck)
                continue;
            if (IsPlayerInRangeOfPoint(i, STORY_DROP_DIST, gStoryDropX, gStoryDropY, gStoryDropZ))
                return Story_Win(Season_ClanId(i));
        }
        return 1;
    }

    if (gStoryCarrier != INVALID_PLAYER_ID)
    {
        if (!IsPlayerConnected(gStoryCarrier) || !Season_IsLogged(gStoryCarrier))
            return StoryCarry_DropAt(gStoryCarrier);
        new Float:x, Float:y, Float:z;
        GetPlayerPos(gStoryCarrier, x, y, z);
        gStoryObjX = x;
        gStoryObjY = y;
        gStoryObjZ = z;
        gStoryObjInterior = GetPlayerInterior(gStoryCarrier);
        gStoryObjWorld = GetPlayerVirtualWorld(gStoryCarrier);
        return StoryCarry_TryDeliver(gStoryCarrier);
    }

    foreach (new i : Player)
        StoryCarry_TryPickup(i);
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    #pragma unused killerid, reason
    if (gStoryPhase == STORY_FIGHT && gStoryCarrier == playerid)
        StoryCarry_DropAt(playerid);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    if (gStoryCarrier == playerid)
        StoryCarry_DropAt(playerid);
    return 1;
}

hook OnVehicleDeath(vehicleid, killerid)
{
    #pragma unused killerid
    if (gStoryPhase != STORY_FIGHT || vehicleid != gStoryTruck || gStoryTruck == 0)
        return 1;

    new Float:x, Float:y, Float:z;
    GetVehiclePos(vehicleid, x, y, z);
    gStoryTruck = 0;
    if (z < 0.0)
        return Story_NoWinner("El objetivo se perdio. No hay ganador.");

    StoryCarry_SpawnCrate(x, y, z);
    Season_MsgAll("El camion quedo destruido. La caja esta en el piso.");
    printf("[story] convoy crate dropped");
    return 1;
}
