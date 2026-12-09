// Map loader: one file per county, only the active county's objects exist.
//
// The county files (ls.pwn, sf.pwn, ...) only create objects. Every
// CreateDynamicObject inside them goes through Maps_CreateObject (see the
// #define in maps.pwn), which remembers the id, so unloading a county is generic
// and nobody has to write the matching DestroyDynamicObject calls.
//
// Objects in global.pwn are created once and never destroyed.
//
// RemoveBuildingForPlayer cannot be undone without a reconnect, so the removals
// of every county are applied on connect, whatever county is active.

#include <pp-hooks>

native Maps_RealCreateDynamicObject(modelid, Float:x, Float:y, Float:z, Float:rx, Float:ry, Float:rz, worldid = -1, interiorid = -1, playerid = -1, Float:streamdistance = STREAMER_OBJECT_SD, Float:drawdistance = STREAMER_OBJECT_DD, STREAMER_TAG_AREA:areaid = STREAMER_TAG_AREA:-1, priority = 0) = CreateDynamicObject;

static List:gMapsCountyObjects;
static bool:gMapsTracking = false;
static gMapsCounty = -1;

stock Maps_CreateObject(modelid, Float:x, Float:y, Float:z, Float:rx, Float:ry, Float:rz, worldid = -1, interiorid = -1, playerid = -1, Float:streamdistance = STREAMER_OBJECT_SD, Float:drawdistance = STREAMER_OBJECT_DD, STREAMER_TAG_AREA:areaid = STREAMER_TAG_AREA:-1, priority = 0)
{
    new id = _:Maps_RealCreateDynamicObject(modelid, x, y, z, rx, ry, rz, worldid, interiorid, playerid,
        streamdistance, drawdistance, areaid, priority);

    if (gMapsTracking && id != INVALID_STREAMER_ID)
        list_add(gMapsCountyObjects, id);

    return id;
}

stock Maps_GetLoadedCounty()
{
    return gMapsCounty;
}

stock Maps_UnloadCounty()
{
    new count = list_size(gMapsCountyObjects);
    for (new i = 0; i < count; i++)
    {
        DestroyDynamicObject(STREAMER_TAG_OBJECT:list_get(gMapsCountyObjects, i));
    }
    list_clear(gMapsCountyObjects);

    if (gMapsCounty != -1)
        printf("[maps] unloaded county %d (%d objects)", gMapsCounty, count);

    gMapsCounty = -1;
    return count;
}

// Called by boundaries.pwn whenever the active county is set (start-up,
// rotation, /cambiarcondado). Runs before players are teleported, so the new
// county's maps already exist when they arrive.
stock Maps_OnCountyChange(county)
{
    if (county == gMapsCounty)
        return 0;

    Maps_UnloadCounty();

    gMapsTracking = true;
    switch (county)
    {
        case BOUNDARY_LOS_SANTOS: Maps_LS_Load();
        case BOUNDARY_SAN_FIERRO: Maps_SF_Load();
        case BOUNDARY_LAS_VENTURAS: Maps_LV_Load();
        case BOUNDARY_RED_COUNTRY: Maps_RC_Load();
        case BOUNDARY_TIERRA_ROBADA: Maps_TR_Load();
    }
    gMapsTracking = false;

    gMapsCounty = county;
    printf("[maps] loaded county %d (%d objects)", county, list_size(gMapsCountyObjects));
    return 1;
}

hook OnGameModeInit()
{
    gMapsCountyObjects = list_new();
    Maps_RegisterModels();

    gMapsTracking = false;
    Maps_Global_Load();
    printf("[maps] global maps loaded");
    return 1;
}

hook OnGameModeExit()
{
    Maps_UnloadCounty();
    list_delete(gMapsCountyObjects);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    Maps_Global_RemoveBuildings(playerid);
    Maps_LS_RemoveBuildings(playerid);
    Maps_SF_RemoveBuildings(playerid);
    Maps_LV_RemoveBuildings(playerid);
    Maps_RC_RemoveBuildings(playerid);
    Maps_TR_RemoveBuildings(playerid);
    return 1;
}
