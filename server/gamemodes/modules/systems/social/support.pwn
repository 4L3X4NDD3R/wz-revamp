#include <pp-hooks>

#define COOLDOWN_CURE   (60 * 1000)   // 60 s en milisegundos
#define COOLDOWN_AMMO   (60 * 1000)   // 60 s en milisegundos
#define COOLDOWN_REPAIR   (60 * 1000)   // 60 s en milisegundos
#define COOLDOWN_PLATES   (60 * 1000)   // 60 s en milisegundos
#define COOLDOWN_CURE_VIP   (30 * 1000)   // 30 s en milisegundos para VIP
#define COOLDOWN_AMMO_VIP   (30 * 1000)   // 30 s en milisegundos para VIP
#define COOLDOWN_REPAIR_VIP   (30 * 1000)   // 30 s en milisegundos para VIP
#define COOLDOWN_PLATES_VIP   (30 * 1000)   // 30 s en milisegundos para VIP

new LastCure[MAX_PLAYERS];
new LastAmmo[MAX_PLAYERS];
new LastRepair[MAX_PLAYERS];
new LastPlates[MAX_PLAYERS];

CMD:curar(playerid, params[])
{
    new id;
    if (Player[playerid][Class] != CLASS_SUPPORT) return SendWZMessage(playerid, COLOR_CRIMSON, "No eres clase apoyo");
    if (sscanf(params, "u", id)) return SendWZMessage(playerid, COLOR_CRIMSON, "No has ingresado a una ID");
    if (!IsPlayerConnected(id) || id == INVALID_PLAYER_ID) return SendWZMessage(playerid, COLOR_CRIMSON, "Jugador no conectado o inexistente");
    if (id == playerid) return SendWZMessage(playerid, COLOR_CRIMSON, "No puedes curarte a ti mismo");

    new cooldownCure = (Player[playerid][VIPLevel] >= 1) ? COOLDOWN_CURE_VIP : COOLDOWN_CURE;
    if (GetTickCount() - LastCure[playerid] < cooldownCure)
    {
        new remaining = (cooldownCure - (GetTickCount() - LastCure[playerid]) + 999) / 1000;
        /*  +999 ms para redondear hacia arriba  */

        format(szString, sizeof szString,
               "Faltan %d segundo%s para que puedas volver a curar.",
               remaining, remaining == 1 ? "" : "s");
        return SendWZMessage(playerid, COLOR_CRIMSON, szString);
    }

    new Float:pHealth;
    GetPlayerHealth(id, pHealth);
    if (pHealth >= 100) return SendWZMessage(playerid, COLOR_CRIMSON, "Este jugador ya esta curado");
    {
        new Float:pos[3];
        GetPlayerPos(id, pos[0], pos[1], pos[2]);
        if (IsPlayerInRangeOfPoint(playerid, 3.0, pos[0], pos[1], pos[2]))
        {
            new name1[MAX_PLAYER_NAME], name2[MAX_PLAYER_NAME];
            SetPlayerHealth(id, 100.0);
            LastCure[playerid] = GetTickCount();

            GetPlayerName(playerid, name1, MAX_PLAYER_NAME);
            GetPlayerName(id, name2, MAX_PLAYER_NAME);

            format(szString, 128, "Fuiste curado por %s", name1);
            SendWZMessage(id, COLOR_GREEN, szString);
            format(szString, 128, "Curaste a %s", name2);
            SendWZMessage(playerid, COLOR_GREEN, szString);

            PlayerPlaySound(id, 20802, pos[0], pos[1], pos[2]); // Sonido de curacion
            PlayerPlaySound(playerid, 20802, pos[0], pos[1], pos[2]); // Sonido de curacion

            Player[playerid][HealsGiven]++;
            CallingCards_TryUnlockAll(playerid);
            Perks_OnHealGiven(playerid, id);
        }
        else SendWZMessage(playerid, COLOR_CRIMSON, "No estas lo suficientemente cerca");
    }
    return 1;
}

CMD:darm(playerid, params[])
{
    new id;
    if (Player[playerid][Class] != CLASS_SUPPORT) return SendWZMessage(playerid, COLOR_CRIMSON, "No eres clase apoyo");
    if (sscanf(params, "u", id)) return SendWZMessage(playerid, COLOR_CRIMSON, "No has ingresado a una ID");
    if (!IsPlayerConnected(id) || id == INVALID_PLAYER_ID) return SendWZMessage(playerid, COLOR_CRIMSON, "Jugador no conectado o inexistente");
    if (id == playerid) return SendWZMessage(playerid, COLOR_CRIMSON, "No puedes darte municion a ti mismo");

    new cooldownAmmo = (Player[playerid][VIPLevel] >= 1) ? COOLDOWN_AMMO_VIP : COOLDOWN_AMMO;
    if (GetTickCount() - LastAmmo[playerid] < cooldownAmmo)
    {
        new remaining = (cooldownAmmo - (GetTickCount() - LastAmmo[playerid]) + 999) / 1000;

        format(szString, sizeof szString,
               "Faltan %d segundo%s para que puedas volver a dar munición.",
               remaining, remaining == 1 ? "" : "s");
        return SendWZMessage(playerid, COLOR_CRIMSON, szString);
    }

    new Float:pos[3];
    GetPlayerPos(id, pos[0], pos[1], pos[2]);
    if (IsPlayerInRangeOfPoint(playerid, 3.0, pos[0], pos[1], pos[2]))
    {
        new name1[MAX_PLAYER_NAME], name2[MAX_PLAYER_NAME];
        LastAmmo[playerid] = GetTickCount();

        GetPlayerName(playerid, name1, MAX_PLAYER_NAME);
        GetPlayerName(id, name2, MAX_PLAYER_NAME);

        format(szString, 128, "%s te dio municion", name1);
        SendWZMessage(id, COLOR_GREEN, szString);
        format(szString, 128, "Diste municion a %s", name2);
        SendWZMessage(playerid, COLOR_GREEN, szString);

        PlayerPlaySound(id, 36401, pos[0], pos[1], pos[2]);
        PlayerPlaySound(playerid, 36401, pos[0], pos[1], pos[2]);

        Player[playerid][AmmoGiven]++;
        CallingCards_TryUnlockAll(playerid);
    }
    else return SendWZMessage(playerid, COLOR_CRIMSON, "No estas lo suficientemente cerca");
    return 1;
}

CMD:reparar(playerid, params[])
{
    new target;
    if (Player[playerid][Class] != CLASS_SUPPORT)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No eres clase apoyo.");

    if (sscanf(params, "u", target))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Debes ingresar la ID del jugador a reparar.  Ej: /reparar 15");

    if (!IsPlayerConnected(target) || target == INVALID_PLAYER_ID)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Jugador no conectado o inexistente.");

    if (target == playerid)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No puedes repararte a ti mismo.");

    /* ------------- cooldown ------------- */
    new cooldownRepair = (Player[playerid][VIPLevel] >= 1) ? COOLDOWN_REPAIR_VIP : COOLDOWN_REPAIR;
    if (GetTickCount() - LastRepair[playerid] < cooldownRepair)
    {
        new remaining = (cooldownRepair -
                         (GetTickCount() - LastRepair[playerid]) + 999) / 1000;

        format(szString, sizeof szString,
               "Faltan %d segundo%s para volver a reparar.",
               remaining, remaining == 1 ? "" : "s");
        return SendWZMessage(playerid, COLOR_CRIMSON, szString);
    }

    /* ------------- vehículo destino ------------- */
    if (!IsPlayerInAnyVehicle(target))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Ese jugador no está en un vehículo.");

    new vehicleid = GetPlayerVehicleID(target);
    if (!IsValidVehicle(vehicleid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Vehículo inválido o destruido.");

    new Float:vPos[3];
    GetVehiclePos(vehicleid, vPos[0], vPos[1], vPos[2]);

    if (!IsPlayerInRangeOfPoint(playerid, 4.0, vPos[0], vPos[1], vPos[2]))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Debes estar más cerca del vehículo para repararlo.");

    new Float:health;
    GetVehicleHealth(vehicleid, health);

    if (IsAircraft(GetVehicleModel(vehicleid)))
    {
        if (health >= 2499.0)
            return SendWZMessage(playerid, COLOR_CRIMSON,
                                 "Ese vehículo ya está totalmente reparado.");
    }
    else if (IsHeavyVehicle(GetVehicleModel(vehicleid)))
    {
        if (health >= 4999.0)
            return SendWZMessage(playerid, COLOR_CRIMSON,
                                 "Ese vehículo ya está totalmente reparado.");
    }
    else if (health >= 999.0)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Ese vehículo ya está totalmente reparado.");

    /* ------------- efectuar reparación ------------- */
    SetVehicleHealth(vehicleid, 1000.0);
    LastRepair[playerid] = GetTickCount();

    new nameMe[MAX_PLAYER_NAME], nameTo[MAX_PLAYER_NAME];
    GetPlayerName(playerid, nameMe, MAX_PLAYER_NAME);
    GetPlayerName(target,   nameTo, MAX_PLAYER_NAME);

    format(szString, 128, "Reparaste el vehículo de %s.", nameTo);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, 128, "%s reparó tu vehículo.", nameMe);
    SendWZMessage(target, COLOR_GREEN, szString);

    foreach (new i:Player)
    {
        if (IsPlayerConnected(i))
        {
            if (IsPlayerInRangeOfPoint(i, 10.0, vPos[0], vPos[1], vPos[2]))
            {
                PlayerPlaySound(target, 32000, vPos[0], vPos[1], vPos[2]);
            }
        }
    }

    return 1;
}

CMD:darplacas(playerid, params[])
{
    new id;
    if (Player[playerid][Class] != CLASS_SUPPORT) return SendWZMessage(playerid, COLOR_CRIMSON, "No eres clase apoyo");
    if (sscanf(params, "u", id)) return SendWZMessage(playerid, COLOR_CRIMSON, "No has ingresado a una ID");
    if (!IsPlayerConnected(id) || id == INVALID_PLAYER_ID) return SendWZMessage(playerid, COLOR_CRIMSON, "Jugador no conectado o inexistente");
    if (id == playerid) return SendWZMessage(playerid, COLOR_CRIMSON, "No puedes darte placas a ti mismo");

    new cooldownPlates = (Player[playerid][VIPLevel] >= 1) ? COOLDOWN_PLATES_VIP : COOLDOWN_PLATES;
    if (GetTickCount() - LastPlates[playerid] < cooldownPlates)
    {
        new remaining = (cooldownPlates - (GetTickCount() - LastPlates[playerid]) + 999) / 1000;

        format(szString, sizeof szString,
               "Faltan %d segundo%s para que puedas volver a dar placas.",
               remaining, remaining == 1 ? "" : "s");
        return SendWZMessage(playerid, COLOR_CRIMSON, szString);
    }

    new Float:pos[3];
    GetPlayerPos(id, pos[0], pos[1], pos[2]);
    if (IsPlayerInRangeOfPoint(playerid, 3.0, pos[0], pos[1], pos[2]))
    {
        new name1[MAX_PLAYER_NAME], name2[MAX_PLAYER_NAME];
        Backpack[id][Plates] = 2;
        LastPlates[playerid] = GetTickCount();

        GetPlayerName(playerid, name1, MAX_PLAYER_NAME);
        GetPlayerName(id, name2, MAX_PLAYER_NAME);

        format(szString, 128, "%s te dio placas de armadura", name1);
        SendWZMessage(id, COLOR_GREEN, szString);
        format(szString, 128, "Diste placas de armadura a %s", name2);
        SendWZMessage(playerid, COLOR_GREEN, szString);

        PlayerPlaySound(id, 5602, pos[0], pos[1], pos[2]);
        PlayerPlaySound(playerid, 5602, pos[0], pos[1], pos[2]);
    }
    else return SendWZMessage(playerid, COLOR_CRIMSON, "No estas lo suficientemente cerca");
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    LastCure[playerid] = 0;
    LastAmmo[playerid] = 0;
    LastRepair[playerid] = 0;
    LastPlates[playerid] = 0;
    return 1;
}
