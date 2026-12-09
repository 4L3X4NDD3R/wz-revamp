#include <pp-hooks>

#define PLATFORM_MODEL      19848
#define INVALID_PLATFORM_ID INVALID_OBJECT_ID

new PlatformObj[MAX_PLAYERS][2];

// ----------------------------------------------------------------
// Internal helpers
// ----------------------------------------------------------------

static bool:IsMaverick(modelid)
{
    return modelid == 487 || modelid == 497;
}

static DestroyPlatform(playerid)
{
    if (PlatformObj[playerid][0] != INVALID_PLATFORM_ID)
    {
        DestroyDynamicObject(PlatformObj[playerid][0]);
        DestroyDynamicObject(PlatformObj[playerid][1]);
        PlatformObj[playerid][0] = INVALID_PLATFORM_ID;
        PlatformObj[playerid][1] = INVALID_PLATFORM_ID;
    }
}

// ----------------------------------------------------------------
// Init / cleanup
// ----------------------------------------------------------------

hook OnPlayerConnect(playerid)
{
    PlatformObj[playerid][0] = INVALID_PLATFORM_ID;
    PlatformObj[playerid][1] = INVALID_PLATFORM_ID;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    DestroyPlatform(playerid);
    return 1;
}

hook OnPlayerStateChange(playerid, PLAYER_STATE:newstate, PLAYER_STATE:oldstate)
{
    if (PlatformObj[playerid][0] == INVALID_PLATFORM_ID) return 1;

    if (newstate == PLAYER_STATE_DRIVER)
    {
        if (!IsMaverick(GetVehicleModel(GetPlayerVehicleID(playerid))))
            DestroyPlatform(playerid);
    }
    else
    {
        DestroyPlatform(playerid);
    }
    return 1;
}

// ----------------------------------------------------------------
// Command
// ----------------------------------------------------------------

CMD:plataforma(playerid, params[])
{
    if (GetPlayerState(playerid) != PLAYER_STATE_DRIVER)
        return SendWZMessage(playerid, COLOR_ERROR, "Debes ser el conductor de un Maverick.");

    new vehicleid = GetPlayerVehicleID(playerid);
    if (!IsMaverick(GetVehicleModel(vehicleid)))
        return SendWZMessage(playerid, COLOR_ERROR, "Solo disponible en Maverick o Police Maverick.");

    if (PlatformObj[playerid][0] != INVALID_PLATFORM_ID)
    {
        DestroyPlatform(playerid);
        SendWZMessage(playerid, COLOR_GREEN, "Plataforma retirada.");
        return 1;
    }

    PlatformObj[playerid][0] = CreateDynamicObject(PLATFORM_MODEL, 0.0, 0.0, -1000.0, 0.0, 0.0, 0.0);
    PlatformObj[playerid][1] = CreateDynamicObject(PLATFORM_MODEL, 0.0, 0.0, -1000.0, 0.0, 0.0, 0.0);
    AttachDynamicObjectToVehicle(PlatformObj[playerid][0], vehicleid,  1.4,  0.5, -1.0, 0.0, 0.0, -180.0);
    AttachDynamicObjectToVehicle(PlatformObj[playerid][1], vehicleid, -1.4,  0.5, -1.0, 0.0, 0.0,    0.0);

    SendWZMessage(playerid, COLOR_GREEN, "Plataforma activada. Usa /plataforma para retirarla.");
    return 1;
}
