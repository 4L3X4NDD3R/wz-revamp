#include <pp-hooks>

#include <string>

#define MAX_VEHICULOS 100
#define INVALID_PLAYER_VEHICLE_ID 0   // 0 ? ningún vehículo asignado

new playerVehicleList[MAX_PLAYERS][MAX_VEHICULOS];

// Helper function to find and clear vehicle ID conflicts
// If excludePlayerid is -1, clears from all players
stock ClearVehicleIDFromOtherPlayers(vehicleid, excludePlayerid)
{
    foreach (new i : Player)
    {
        if ((excludePlayerid == -1 || i != excludePlayerid) && PlayerVehicle[i] == vehicleid)
        {
            PlayerVehicle[i] = INVALID_PLAYER_VEHICLE_ID;
        }
    }
}

hook OnPlayerConnect(playerid)
{
    PlayerVehicle[playerid] = INVALID_PLAYER_VEHICLE_ID;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (PlayerVehicle[playerid] != INVALID_PLAYER_VEHICLE_ID)
    {
        DestroyVehicle(PlayerVehicle[playerid]);
        PlayerVehicle[playerid] = INVALID_PLAYER_VEHICLE_ID;
    }
    return 1;
}

stock bool:IsPlayerInOwnVehicleZone(playerid)
{
    new zone = GetPVarInt(playerid, "zone_id");
    if (zone == -1) return false;

    if (ZoneData[zone][ClanID] == PlayerClan[playerid][ClanID] &&
            ZoneData[zone][Type] == ZONE_TYPE_VEHICLE)
    {
        return true;
    }

    return false;
}

/* Returns true if player can spawn/drive this aircraft (role + class + subdivision + specialties). */
stock bool:CanPlayerUseAircraft(playerid, modelid)
{
    if (RandomMode[playerid])
        return true;

    if (PlayerSubdivision[playerid][Type] != 1)
        return false;

    new E_AIRCRAFT_ROLE:role = GetAircraftRole(modelid);

    switch (role)
    {
        case AIRCRAFT_ROLE_TRANSPORT, AIRCRAFT_ROLE_SUPPORT, AIRCRAFT_ROLE_UAV:
            return (Player[playerid][Class] == CLASS_PILOT_TRANSPORT || Player[playerid][Class] == CLASS_PILOT);
        case AIRCRAFT_ROLE_CAS, AIRCRAFT_ROLE_BOMBER:
            return (Player[playerid][Class] == CLASS_PILOT && SpecialtiesEnabled);
        case AIRCRAFT_ROLE_NONE:
        {
            if (IsAircraft(modelid))
                return (Player[playerid][Class] == CLASS_PILOT_TRANSPORT || (Player[playerid][Class] == CLASS_PILOT && SpecialtiesEnabled));
            return false;
        }
    }
    return false;
}

/* ------------------------------------------------------------------ */
/*                         COMANDO /v                                 */
/* ------------------------------------------------------------------ */
CMD:v(playerid, params[])
{
    new bool:canSpawn = false;

    if (CallLocalFunction("Story_IsRunning", ""))
    {
        if (!CallLocalFunction("Story_CanSpawnVehicle", "i", playerid))
            return SendClientMessage(playerid, -1, "Solo puedes spawnear vehiculos en la salida de tu clan.");
        canSpawn = true;
    }
    else if (!RandomMode[playerid])
    {
        if (PlayerClan[playerid][ClanID] > 0)
        {
            if (IsPlayerInRangeOfPoint(
                        playerid, 100.0,
                        PlayerClan[playerid][ClanSpawnX],
                        PlayerClan[playerid][ClanSpawnY],
                        PlayerClan[playerid][ClanSpawnZ]))
            {
                canSpawn = true;
            }
            else if (IsPlayerInOwnVehicleZone(playerid))
            {
                canSpawn = true;
            }
            // VIP can spawn in any zone they own
            else if (Player[playerid][VIPLevel] >= 1)
            {
                new zone = GetPVarInt(playerid, "zone_id");
                if (zone != -1 && ZoneData[zone][ClanID] == PlayerClan[playerid][ClanID])
                {
                    canSpawn = true;
                }
            }
        }
        else
        {
            // get spawn for players without clan based on active boundary
            new activeBoundaryID = GetActiveBoundaryID();
            new Float:spawnX, Float:spawnY, Float:spawnZ, Float:spawnAngle;
            GetNoClanSpawnForBoundary(activeBoundaryID, spawnX, spawnY, spawnZ, spawnAngle);
            
            if (IsPlayerInRangeOfPoint(playerid, 100.0, spawnX, spawnY, spawnZ))
                canSpawn = true;
        }

        if (!canSpawn)
            return SendClientMessage(playerid, -1,
                                     "No puedes spawnear vehículos aquí. Solo en tu spawn o en una zona de vehículos de tu clan.");
    }

    if (IsPlayerInAnyVehicle(playerid))
        return SendClientMessage(playerid, -1,
                                 "No puedes spawnear mientras usas un vehículo.");

    new categoryList[256];
    new list[128];
    new listitem, inputtext[128];

    for (;;)
    {
        categoryList[0] = EOS;
        strcat(categoryList, "Todoterreno\nIndustriales\nServicio Publico\nAviones\nHelicopteros\nMotos\nBotes");
        if (Player[playerid][VIPLevel] >= 1)
            strcat(categoryList, "\nVIP");

        if (!AwaitDialog(playerid, DIALOG_STYLE_LIST,
                    "Selecciona una categoría",
                    categoryList,
                    "Seleccionar", "Cancelar",
                    listitem, inputtext))
            return 1;

        list[0] = EOS;
        switch (listitem)
        {
            case 0:
            {
                format(list, sizeof list,
                       "Sandking\nLandstalker\nBF Injection\nPatriot\nRancher\nMesa");
                new ids[] = {495, 400, 424, 470, 489, 500};
                for (new i = 0; i < sizeof ids; ++i) playerVehicleList[playerid][i] = ids[i];
                for (new i = sizeof ids; i < MAX_VEHICULOS; ++i) playerVehicleList[playerid][i] = -1;
            }
            case 1:
            {
                format(list, sizeof list,
                       "Linerunner\nTrashmaster\nPony\nMule\nBobcat\nRumpo\nPacker");
                new ids[] = {403, 408, 413, 414, 422, 440, 443};
                for (new i = 0; i < sizeof ids; ++i) playerVehicleList[playerid][i] = ids[i];
                for (new i = sizeof ids; i < MAX_VEHICULOS; ++i) playerVehicleList[playerid][i] = -1;
            }
            case 2:
            {
                format(list, sizeof list,
                       "Rhino\nFiretruck\nAmbulancia\nTaxi\nEnforcer\nCoach\nCabbie\nFBI Rancher");
                new ids[] = {432, 407, 416, 420, 427, 437, 438, 490};
                for (new i = 0; i < sizeof ids; ++i) playerVehicleList[playerid][i] = ids[i];
                for (new i = sizeof ids; i < MAX_VEHICULOS; ++i) playerVehicleList[playerid][i] = -1;
            }
            case 3:
            {
                format(list, sizeof list, "Hydra\nShamal\nDodo\nBeagle\nRustler\nAndromada");
                new ids[] = {520, 519, 593, 511, 476, 592};
                for (new i = 0; i < sizeof ids; ++i) playerVehicleList[playerid][i] = ids[i];
                for (new i = sizeof ids; i < MAX_VEHICULOS; ++i) playerVehicleList[playerid][i] = -1;
            }
            case 4:
            {
                format(list, sizeof list,
                       "Hunter\nMaverick\nLeviathan\nRaindance\nPolice Maverick\nSATV");
                new ids[] = {425, 487, 417, 563, 497, 488};
                for (new i = 0; i < sizeof ids; ++i) playerVehicleList[playerid][i] = ids[i];
                for (new i = sizeof ids; i < MAX_VEHICULOS; ++i) playerVehicleList[playerid][i] = -1;
            }
            case 5:
            {
                format(list, sizeof list,
                       "Faggio\nFreeway\nSanchez\nQuad");
                new ids[] = {462, 463, 468, 471};
                for (new i = 0; i < sizeof ids; ++i) playerVehicleList[playerid][i] = ids[i];
                for (new i = sizeof ids; i < MAX_VEHICULOS; ++i) playerVehicleList[playerid][i] = -1;
            }
            case 7:
            {
                if (Player[playerid][VIPLevel] < 1)
                    return SendClientMessage(playerid, -1, "Solo los VIP pueden acceder a esta categoría.");

                format(list, sizeof list,
                       "Monster\nNRG-500\nPCJ-600\nInfernus\nCheetah\nBanshee\nTurismo\nSuper GT\nBullet\nPhoenix\nEuros\nClub\nAlpha\nPredator\nSquallo\nSpeeder\nMarquis\nJetmax");
                new ids[] = {444, 522, 461, 411, 415, 429, 451, 506, 541, 603, 587, 589, 602, 430, 446, 452, 484, 493};
                for (new i = 0; i < sizeof ids; ++i) playerVehicleList[playerid][i] = ids[i];
                for (new i = sizeof ids; i < MAX_VEHICULOS; ++i) playerVehicleList[playerid][i] = -1;
            }
            case 6:
            {
                format(list, sizeof list,
                       "Reefer\nTropic\nGuardia Costera\nDinghy");
                new ids[] = {453, 454, 472, 473};
                for (new i = 0; i < sizeof ids; ++i) playerVehicleList[playerid][i] = ids[i];
                for (new i = sizeof ids; i < MAX_VEHICULOS; ++i) playerVehicleList[playerid][i] = -1;
            }
        }

        if (!AwaitDialog(playerid, DIALOG_STYLE_LIST,
                    "Selecciona un vehículo", list, "Spawnear", "Atrás",
                    listitem, inputtext))
            continue;

        new modelid = playerVehicleList[playerid][listitem];

        if (modelid < 400 || modelid > 611)
            return SendClientMessage(playerid, -1, "Vehículo inválido.");

        if (!RandomMode[playerid])
        {
            if (IsAircraft(modelid))
            {
                if (!CanPlayerUseAircraft(playerid, modelid))
                {
                    if (PlayerSubdivision[playerid][Type] != 1)
                        return SendClientMessage(playerid, -1,
                                                 "Solo los pilotos de la rama aerea pueden spawnear aeronaves. (/cc)");
                    if (GetAircraftRole(modelid) == AIRCRAFT_ROLE_CAS || GetAircraftRole(modelid) == AIRCRAFT_ROLE_BOMBER)
                        return SendClientMessage(playerid, -1,
                                                 "Las aeronaves de combate o bombardero requieren especialidades activadas y clase Piloto de combate. (/cc)");
                    return SendClientMessage(playerid, -1,
                                             "Solo pilotos (rama aerea) pueden spawnear aeronaves. (/cc)");
                }
            }

            if (modelid == 432)
            {
                if (Player[playerid][Class] != CLASS_ENGINEER || PlayerSubdivision[playerid][Type] != 2)
                {
                    return SendClientMessage(playerid, -1,
                                             "¡Solo los ingenieros que pertenezcan a la rama blindada pueden spawnear el tanque! (/cc)");
                }
                if (!SpecialtiesEnabled)
                {
                    return SendClientMessage(playerid, -1,
                                             "¡El tanque solo está disponible con especialidades activadas!");
                }
            }
        }

        /* Destroy the player's previous vehicle */
        if (PlayerVehicle[playerid] != INVALID_PLAYER_VEHICLE_ID)
        {
            DestroyVehicle(PlayerVehicle[playerid]);
            PlayerVehicle[playerid] = INVALID_PLAYER_VEHICLE_ID;
        }

        /* Create the new vehicle */
        new Float:x, Float:y, Float:z, Float:a;
        GetPlayerPos(playerid, x, y, z);
        GetPlayerFacingAngle(playerid, a);

        // respawnDelay: 600 seconds (10 minutes) - vehicle will respawn after being unoccupied for this time
        new vehicleid = CreateVehicle(modelid, x, y, z, a, -1, -1, 600);

        if (vehicleid == INVALID_VEHICLE_ID)
            return SendClientMessage(playerid, -1, "Error al crear el vehículo. Intenta de nuevo.");

        ClearVehicleIDFromOtherPlayers(vehicleid, playerid);

        PlayerVehicle[playerid] = vehicleid;
        LinkVehicleToInterior(PlayerVehicle[playerid], GetPlayerInterior(playerid));
        SetVehicleVirtualWorld(PlayerVehicle[playerid], GetPlayerVirtualWorld(playerid));
        PutPlayerInVehicle(playerid, PlayerVehicle[playerid], 0);

        if (IsAircraft(modelid))
            SetVehicleHealth(PlayerVehicle[playerid], 2500.00);

        if (IsHeavyVehicle(modelid))
            SetVehicleHealth(PlayerVehicle[playerid], 2500.00);

        return 1;
    }
}

/* ------------------------------------------------------------------ */
/*             RESTRICCION DE USO AL CONDUCIR AERONAVES               */
/* ------------------------------------------------------------------ */
hook OnPlayerStateChange(playerid, PLAYER_STATE:newstate, PLAYER_STATE:oldstate)
{
    // disable drive-by: set weapon to fist when fully in vehicle (driver or passenger)
    if (newstate == PLAYER_STATE_DRIVER || newstate == PLAYER_STATE_PASSENGER)
        SetPlayerArmedWeapon(playerid, 0);

    if (newstate == PLAYER_STATE_DRIVER && !RandomMode[playerid])
    {
        new veh = GetPlayerVehicleID(playerid);
        new model = GetVehicleModel(veh);

        if (IsAircraft(model) && !CanPlayerUseAircraft(playerid, model))
        {
            RemovePlayerFromVehicle(playerid);
            if (PlayerSubdivision[playerid][Type] != 1)
                SendClientMessage(playerid, -1,
                                  "Solo pilotos de la rama aerea pueden usar aeronaves. (/cc)");
            else if (GetAircraftRole(model) == AIRCRAFT_ROLE_CAS || GetAircraftRole(model) == AIRCRAFT_ROLE_BOMBER)
                SendClientMessage(playerid, -1,
                                  "Aeronaves de combate o bombardero requieren especialidades y clase Piloto de combate. (/cc)");
            else
                SendClientMessage(playerid, -1,
                                  "Solo pilotos pueden usar aviones o helicopteros. (/cc)");
        }

        if (model == 432)
        {
            if (Player[playerid][Class] != CLASS_ENGINEER || PlayerSubdivision[playerid][Type] != 2)
            {
                RemovePlayerFromVehicle(playerid);
                SendClientMessage(playerid, -1,
                                  "¡Solo la clase Ingeniero puede usar el tanque! (/cc)");
            }
            if (!SpecialtiesEnabled)
            {
                RemovePlayerFromVehicle(playerid);
                SendClientMessage(playerid, -1,
                                  "¡El tanque solo está disponible con especialidades activadas!");
            }
        }
    }
    return 1;
}

forward DestroyVehicleDelayed(vehicleid, playerid);
public DestroyVehicleDelayed(vehicleid, playerid)
{
    DestroyVehicle(vehicleid);
    // Clear vehicle reference from all players to prevent conflicts
    ClearVehicleIDFromOtherPlayers(vehicleid, -1);
    return 1;
}

/* Enganche al evento de explosión/muerte de vehículo */
hook OnVehicleDeath(vehicleid, killerid)
{
    foreach (new i : Player)
    {
        if (PlayerVehicle[i] == vehicleid)
        {
            SetTimerEx("DestroyVehicleDelayed", 5000, false, "ii", vehicleid, i);
            // Don't break, check all players in case of conflicts
        }
    }
    return 1;
}

CMD:ve(playerid, params[])
{
    if (!IsPlayerInAnyVehicle(playerid))
        return SendClientMessage(playerid, -1, "No estás en un vehículo.");

    if (GetPlayerVehicleSeat(playerid) != 0)
        return SendClientMessage(playerid, -1,
                                 "Solo el conductor puede destruir el vehículo.");

    new vehicleid = GetPlayerVehicleID(playerid);
    if (vehicleid == INVALID_VEHICLE_ID)
        return SendClientMessage(playerid, -1, "Vehículo no válido.");

    /* Guardar posición para no caer al vacío */
    new Float:x, Float:y, Float:z;
    GetPlayerPos(playerid, x, y, z);

    RemovePlayerFromVehicle(playerid);
    DestroyVehicle(vehicleid);
    SetPlayerPos(playerid, x, y, z);

    PlayerVehicle[playerid] = INVALID_PLAYER_VEHICLE_ID;
    SendClientMessage(playerid, -1, "Vehículo destruido correctamente.");
    return 1;
}
