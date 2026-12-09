#include <pp-hooks>

#define MIN_PLAYERS_FOR_SPECIALTIES 20

// track removed weapons per player (weaponid -> 1 if removed, 0 if not)
new RemovedWeapons[MAX_PLAYERS][47];

new const E_CLASSES:ClassByIndex[] =
{
    CLASS_ASSAULT,
    CLASS_SUPPORT,
    CLASS_ANTIAIR,
    CLASS_ANTITANK,
    CLASS_ENGINEER,
    CLASS_SNIPER,
    CLASS_PILOT,
    CLASS_PILOT_TRANSPORT
};

#define CLASS_LIST_SIZE (sizeof ClassByIndex)

#define CLASS_UNLIMITED (-1)

static const ClassLimit[CLASS_MAX] =
{
    0,                 // CLASS_NONE
    CLASS_UNLIMITED,   // CLASS_ASSAULT
    CLASS_UNLIMITED,   // CLASS_SUPPORT
    CLASS_UNLIMITED,   // CLASS_ANTIAIR
    CLASS_UNLIMITED,   // CLASS_ANTITANK
    1,                 // CLASS_ENGINEER
    2,                 // CLASS_SNIPER
    2,                 // CLASS_PILOT
    2                  // CLASS_PILOT_TRANSPORT
};

/* ---------- Verificar si una clase es de especialidad ---------- */
stock bool:IsSpecialtyClass(E_CLASSES:classid)
{
    return (ClassLimit[classid] >= 0);
}

/* ---------- Actualizar estado de especialidades ---------- */
stock UpdateSpecialtyStatus()
{
    new bool:newStatus = OnlinePlayers >= MIN_PLAYERS_FOR_SPECIALTIES;
    if (SpecialtiesEnabled != newStatus)
    {
        SpecialtiesEnabled = newStatus;

        if (SpecialtiesEnabled)
            format(szString, sizeof szString,
                   "{00FF00}[INFO] Se han activado las especialidades (%d+ jugadores)",
                   MIN_PLAYERS_FOR_SPECIALTIES);
        else
            format(szString, sizeof szString,
                   "{FF0000}[INFO] Se han desactivado las especialidades (<%d jugadores)",
                   MIN_PLAYERS_FOR_SPECIALTIES);

        SendClientMessageToAll(-1, szString);
        printf("[DEBUG] Especialidades %s (%d jugadores conectados)",
               SpecialtiesEnabled ? "activadas" : "desactivadas", OnlinePlayers);
    }
}

/* ---------- /cc - cambiar de clase ---------- */
CMD:cc(playerid, params[])
{
    if (CallLocalFunction("Story_IsRunning", ""))
        return SendWZMessage(playerid, COLOR_CRIMSON, "No podes cambiar de armamento durante el evento.");

    if (!RandomMode[playerid])
    {
        if (PlayerClan[playerid][ClanID] > 0)
        {
            if (!IsPlayerInRangeOfPoint(playerid, 100.0,
                                        PlayerClan[playerid][ClanSpawnX],
                                        PlayerClan[playerid][ClanSpawnY],
                                        PlayerClan[playerid][ClanSpawnZ]))
                return SendWZMessage(playerid, COLOR_CRIMSON,
                                     "Solo puedes cambiar de armamento en tu spawn de clan.");
        }
        else
        {
            if (!IsPlayerInRangeOfPoint(playerid, 100.0,
                                        2026.8955, 1007.7667, 10.8203))
                return SendWZMessage(playerid, COLOR_CRIMSON,
                                     "Solo puedes cambiar de armamento en tu spawn.");
        }
    }

    ShowClassSelection(playerid);
    return 1;
}

/* ---------- Spawn ---------- */
hook OnPlayerSpawn(playerid)
{
    SetPlayerArmour(playerid, 100.0);
    if (Player[playerid][Class] == CLASS_NONE)
        return ShowClassSelection(playerid);

    // Force class selection if player has a class that requires specialties and specialties are disabled
    if (!RandomMode[playerid] && !SpecialtiesEnabled && ClassRequiresSpecialties[Player[playerid][Class]])
    {
        return ShowClassSelection(playerid);
    }

    GiveClassWeapons(playerid);
    PlayerPlaySound(playerid, 36401, 0.0, 0.0, 0.0); // Sonido de equipamiento

    if (Player[playerid][Class] == CLASS_SUPPORT)
    {
        SetPlayerAttachedObject(playerid, 0, 11738, 1, -0.230999, 0.052999, -0.199000, 96.900009, 87.800025, -5.399996, 0.744000, 0.741000, 0.732000);
    }
    else if (Player[playerid][Class] == CLASS_ENGINEER)
    {
        SetPlayerAttachedObject(playerid, 0, 18633, 8, 0.162000, 0.004000, 0.077000, -89.700042, 4.299996, 81.499954, 1.000000, 0.570999, 0.665000);
    }
    else
    {
        if (IsPlayerAttachedObjectSlotUsed(playerid, 0)) RemovePlayerAttachedObject(playerid, 0);
    }
    return 1;
}

stock bool:ClassSelection_MustForceStay(playerid)
{
    return !RandomMode[playerid]
        && !SpecialtiesEnabled
        && ClassRequiresSpecialties[Player[playerid][Class]];
}

stock GetClassListKey(E_CLASSES:classid, dest[], size)
{
    switch (classid)
    {
        case CLASS_ASSAULT: format(dest, size, "assault");
        case CLASS_SUPPORT: format(dest, size, "support");
        case CLASS_ANTIAIR: format(dest, size, "antiair");
        case CLASS_ANTITANK: format(dest, size, "antitank");
        case CLASS_ENGINEER: format(dest, size, "engineer");
        case CLASS_SNIPER: format(dest, size, "sniper");
        case CLASS_PILOT: format(dest, size, "pilot");
        case CLASS_PILOT_TRANSPORT: format(dest, size, "pilot_transport");
        default: format(dest, size, "none");
    }
    return 1;
}

stock E_CLASSES:ClassSelection_FromKey(const key[])
{
    if (!strcmp(key, "assault", true)) return CLASS_ASSAULT;
    if (!strcmp(key, "support", true)) return CLASS_SUPPORT;
    if (!strcmp(key, "antiair", true)) return CLASS_ANTIAIR;
    if (!strcmp(key, "antitank", true)) return CLASS_ANTITANK;
    if (!strcmp(key, "engineer", true)) return CLASS_ENGINEER;
    if (!strcmp(key, "sniper", true)) return CLASS_SNIPER;
    if (!strcmp(key, "pilot", true)) return CLASS_PILOT;
    if (!strcmp(key, "pilot_transport", true)) return CLASS_PILOT_TRANSPORT;
    return CLASS_NONE;
}

// available/limit: -1 = unlimited. disabled: 1 when specialties block selection.
stock ClassSelection_GetSlotState(playerid, E_CLASSES:classid, &available, &limit, &disabled)
{
    limit = ClassLimit[classid];
    available = CLASS_UNLIMITED;
    disabled = 0;

    if (!RandomMode[playerid] && !SpecialtiesEnabled && ClassRequiresSpecialties[classid])
    {
        disabled = 1;
        if (limit >= 0)
            available = 0;
        return 1;
    }

    if (limit >= 0)
    {
        new clanid = PlayerClan[playerid][ClanID];
        new count = (clanid > 0) ? CountClanMembersInClass(clanid, classid) : 0;
        // Current player already in this class does not consume an extra slot when re-picking.
        if (clanid > 0 && Player[playerid][Class] == classid && count > 0)
            count--;
        available = limit - count;
        if (available < 0)
            available = 0;
    }
    return 1;
}

stock bool:ApplyClassSelection(playerid, E_CLASSES:selectedClass)
{
    if (selectedClass == CLASS_NONE || selectedClass >= CLASS_MAX)
        return false;

    if (!RandomMode[playerid])
    {
        if (!SpecialtiesEnabled && ClassRequiresSpecialties[selectedClass])
        {
            new className[32];
            GetClassName(selectedClass, className, sizeof className);
            format(szString, sizeof szString,
                   "La clase %s esta desactivada hasta que haya %d jugadores.",
                   className, MIN_PLAYERS_FOR_SPECIALTIES);
            SendWZMessage(playerid, COLOR_CRIMSON, szString);
            return false;
        }
    }

    if (!RandomMode[playerid] && PlayerClan[playerid][ClanID] > 0)
    {
        new clanid = PlayerClan[playerid][ClanID];
        new limit = ClassLimit[selectedClass];
        new count = CountClanMembersInClass(clanid, selectedClass);

        if (Player[playerid][Class] == selectedClass && count > 0)
            count--;

        if (limit >= 0 && count >= limit)
        {
            new className[32];
            GetClassName(selectedClass, className, sizeof className);
            format(szString, sizeof szString,
                   "Limite de jugadores en clase %s alcanzado.", className);
            SendWZMessage(playerid, COLOR_CRIMSON, szString);
            return false;
        }
    }

    for (new i = 0; i < 47; i++)
        RemovedWeapons[playerid][i] = 0;

    Player[playerid][Class] = selectedClass;
    GiveClassWeapons(playerid);

    if (selectedClass == CLASS_SUPPORT)
    {
        SetPlayerAttachedObject(playerid, 0, 11738, 1, -0.230999, 0.052999, -0.199000, 96.900009, 87.800025, -5.399996, 0.744000, 0.741000, 0.732000);
    }
    else if (selectedClass == CLASS_ENGINEER)
    {
        SetPlayerAttachedObject(playerid, 0, 18633, 8, 0.162000, 0.004000, 0.077000, -89.700042, 4.299996, 81.499954, 1.000000, 0.570999, 0.665000);
    }
    else if (IsPlayerAttachedObjectSlotUsed(playerid, 0))
    {
        RemovePlayerAttachedObject(playerid, 0);
    }

    new className[32];
    GetClassName(selectedClass, className, sizeof className);
    format(szString, sizeof szString,
           "Has seleccionado la clase: {FF5555}%s{FFFFFF} - usa /cc para cambiarla",
           className);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    if (IsPlayerInAnyVehicle(playerid))
    {
        new vehicleid = GetPlayerVehicleID(playerid);
        new modelid = GetVehicleModel(vehicleid);
        if (IsValidVehicle(vehicleid) && (IsAircraft(modelid) || modelid == 432))
        {
            RemovePlayerFromVehicle(playerid);
            SendWZMessage(playerid, COLOR_CRIMSON,
                          "Has sido expulsado del vehiculo para cambiar de clase.");
        }
    }

    Mortar_ClearMark(playerid);
    return true;
}

stock ShowClassSelection(playerid)
{
    if (Cef_IsPlayerReady(playerid))
        return CefClass_Open(playerid);

    new classList[512];
    new listitem, inputtext[128];

    for (;;)
    {
        BuildClassListForPlayer(playerid, classList, sizeof classList);
        if (!AwaitDialog(playerid, DIALOG_STYLE_LIST,
                   "Selecciona tu Clase",
                   classList,
                   "Seleccionar", "Salir",
                   listitem, inputtext))
        {
            if (ClassSelection_MustForceStay(playerid))
            {
                new className[32];
                GetClassName(E_CLASSES:Player[playerid][Class], className, sizeof className);
                format(szString, sizeof szString,
                       "Debes cambiar de clase. La clase %s esta desactivada hasta que haya %d jugadores.",
                       className, MIN_PLAYERS_FOR_SPECIALTIES);
                SendWZMessage(playerid, COLOR_CRIMSON, szString);
                continue;
            }

            return SendClientMessage(playerid, -1, "/cc para cambiar de clase");
        }

        if (listitem < 0 || listitem >= CLASS_LIST_SIZE)
            return 0;

        ApplyClassSelection(playerid, ClassByIndex[listitem]);
        return 1;
    }
}

/* ---------- Construir lista de clases ---------- */
stock BuildClassListForPlayer(playerid, dest[], size)
{
    new clanid = PlayerClan[playerid][ClanID];
    new buffer[128], count;

    dest[0] = '\0';

    for (new i = 0; i < CLASS_LIST_SIZE; i++)
    {
        new E_CLASSES:classid = ClassByIndex[i];
        new className[32];
        GetClassName(classid, className, sizeof className);

        new limit = ClassLimit[classid];

        if (limit >= 0 && clanid > 0)
            count = CountClanMembersInClass(clanid, classid);

        if (!RandomMode[playerid])
        {
            /* Modo normal */
            if (!SpecialtiesEnabled && ClassRequiresSpecialties[classid])
            {
                format(buffer, sizeof buffer,
                       "{AAAAAA}%s (desactivada)\n", className);
            }
            else if (limit >= 0)
            {
                new left = limit - count;

                if (left > 0)
                    format(buffer, sizeof buffer,
                           "%s {33FF33}(%d disponibles)\n", className, left);
                else
                    format(buffer, sizeof buffer,
                           "%s {FF0000}(0 disponibles)\n", className);
            }
            else
            {
                /* ilimitadas */
                format(buffer, sizeof buffer, "%s\n", className);
            }
        }
        else
        {
            /* RandomMode */
            format(buffer, sizeof buffer,
                   "%s {AAAAAA}(Random)\n", className);
        }

        strcat(dest, buffer, size);
    }
}

/* ---------- Contar miembros de clan en una clase ---------- */
stock CountClanMembersInClass(clanid, E_CLASSES:classid)
{
    new count = 0;
    foreach (new i : Player)
    {
        if (!IsPlayerConnected(i)) continue;
        if (PlayerClan[i][ClanID] == clanid && Player[i][Class] == classid)
            count++;
    }
    return count;
}

hook OnPlayerConnect(playerid)
{
    // clear removed weapons on connect
    for (new i = 0; i < 47; i++)
    {
        RemovedWeapons[playerid][i] = 0;
    }
    
    UpdateSpecialtyStatus();
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    UpdateSpecialtyStatus();
    return 1;
}

/* ---------- Nombres legibles de clases ---------- */
stock GetClassName(E_CLASSES:classid, dest[], size)
{
    switch (classid)
    {
        case CLASS_ASSAULT: format(dest, size, "Asalto");
        case CLASS_SUPPORT: format(dest, size, "Apoyo");
        case CLASS_ANTIAIR: format(dest, size, "Anti-aereo");
        case CLASS_ANTITANK: format(dest, size, "Anti-tanque");
        case CLASS_ENGINEER: format(dest, size, "Ingeniero");
        case CLASS_SNIPER: format(dest, size, "Francotirador");
        case CLASS_PILOT: format(dest, size, "Piloto de combate");
        case CLASS_PILOT_TRANSPORT: format(dest, size, "Piloto de transporte");
        default:
            format(dest, size, "Sin clase");
    }
    return 1;
}

/* ---------- Armas por clase ---------- */
stock GiveClassWeapons(playerid)
{
    ResetPlayerWeapons(playerid);
    new E_CLASSES:cl = E_CLASSES:Player[playerid][Class];
    if (cl == CLASS_NONE) return 0;

    new bool:hasAmmoZone = false;

    if (PlayerClan[playerid][ClanID] > 0)
    {
        for (new zone = 0; zone < MAX_ZONES; zone++)
        {
            if (PlayerClan[playerid][ClanID] > 0 && ZoneData[zone][ClanID] == PlayerClan[playerid][ClanID] &&
                    ZoneData[zone][Type] == ZONE_TYPE_AMMO)
            {
                hasAmmoZone = true;
                break;
            }
        }
    }

    new bool:receivedBonus = false;
    for (new i = 0; i < MAX_CLASS_WEAPONS; i++)
    {
        new wid = ClassWeaponAmmo[cl][i][0];
        new maxAmmo = ClassWeaponAmmo[cl][i][1];
        if (wid == 0) break;

        // skip weapon if player removed it
        if (RemovedWeapons[playerid][wid] == 1)
            continue;

        if (hasAmmoZone && !receivedBonus)
        {
            maxAmmo = floatround(maxAmmo * 1.5, floatround_ceil);
            SendWZMessage(playerid, COLOR_GREEN,
                          "Tu clan posee una zona de municion: has recibido municion extra.");
            receivedBonus = true;
        }

        // VIP gets double ammo for all weapons
        if (Player[playerid][VIPLevel] >= 1)
        {
            maxAmmo = maxAmmo * 2;
        }

        if (maxAmmo < 1) maxAmmo = 1;

        GivePlayerWeapon(playerid, wid, maxAmmo);
    }

    /* flags extra */
    // SetCbugAllowed(!(cl == CLASS_SNIPER || cl == CLASS_ENGINEER), playerid);
    HidePlayerDialog(playerid);
    return 1;
}

CMD:quitararma(playerid, params[])
{
    new WEAPON:currentWeapon = GetPlayerWeapon(playerid);
    
    // check if player has a weapon (not unarmed)
    if (currentWeapon == WEAPON_UNARMED || currentWeapon == WEAPON:0)
    {
        return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes ninguna arma en la mano.");
    }
    
    // remove the weapon from inventory
    RemovePlayerWeapon(playerid, currentWeapon);
    
    // mark weapon as removed so it won't be given on spawn
    RemovedWeapons[playerid][_:currentWeapon] = 1;
    
    // get weapon name for message
    new weaponName[32];
    GetWeaponName(currentWeapon, weaponName, sizeof(weaponName));
    
    format(szString, sizeof(szString), "Has quitado tu %s del inventario. No se te dara al spawneear hasta que cambies de clase (/cc).", weaponName);
    SendWZMessage(playerid, COLOR_GREEN, szString);
    
    return 1;
}