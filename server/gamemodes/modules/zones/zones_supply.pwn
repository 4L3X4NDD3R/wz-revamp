#include <pp-hooks>

// Cooldown per player per zone (zone ID as index)
new LastSupplyUse[MAX_PLAYERS][MAX_ZONES];

// Check if player is in a supply zone (medkit or ammo) owned by their clan
stock bool:IsPlayerInOwnSupplyZone(playerid)
{
    new zone = GetPVarInt(playerid, "zone_id");
    if (zone == -1) return false;

    if (ZoneData[zone][ClanID] == PlayerClan[playerid][ClanID] &&
            (ZoneData[zone][Type] == ZONE_TYPE_MEDKIT || ZoneData[zone][Type] == ZONE_TYPE_AMMO))
    {
        return true;
    }

    return false;
}

CMD:suministros(playerid, params[])
{
    if (RandomMode[playerid] == true)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No puedes usar suministros en modo random.");
    
    new zone = GetPVarInt(playerid, "zone_id");
    if (zone == -1)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No estas dentro de ninguna zona.");
    
    if (ZoneData[zone][ClanID] != PlayerClan[playerid][ClanID])
        return SendWZMessage(playerid, COLOR_CRIMSON, "Esta zona no pertenece a tu clan.");
    
    if (ZoneData[zone][Type] != ZONE_TYPE_MEDKIT && ZoneData[zone][Type] != ZONE_TYPE_AMMO)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Esta zona no es de tipo suministros.");
    
    // Check cooldown (per player per zone)
    new cooldownTime = (Player[playerid][VIPLevel] >= 1) ? SUPPLY_COOLDOWN_VIP : SUPPLY_COOLDOWN_NORMAL;
    new timeElapsed = GetTickCount() - LastSupplyUse[playerid][zone];
    
    if (timeElapsed < cooldownTime)
    {
        new remaining = (cooldownTime - timeElapsed + 999) / 1000;
        format(szString, sizeof(szString),
               "Debes esperar %d segundo%s antes de poder usar suministros nuevamente en esta zona.",
               remaining, remaining == 1 ? "" : "s");
        return SendWZMessage(playerid, COLOR_CRIMSON, szString);
    }
    
    // Determine base values based on VIP level
    new baseMedkit = (Player[playerid][VIPLevel] >= 1) ? 3 : 1;
    new baseAmmo = (Player[playerid][VIPLevel] >= 1) ? 3 : 1;
    
    // Restore supplies based on zone type
    switch (ZoneData[zone][Type])
    {
        case ZONE_TYPE_MEDKIT:
        {
            Backpack[playerid][Medkit] = baseMedkit;
            format(szString, sizeof(szString),
                   "Has obtenido %d botiquin%s de la zona de suministros.",
                   baseMedkit, baseMedkit == 1 ? "" : "es");
            SendWZMessage(playerid, COLOR_GREEN, szString);
            
            // Update cooldown timer only after successfully giving supplies
            LastSupplyUse[playerid][zone] = GetTickCount();
        }
        case ZONE_TYPE_AMMO:
        {
            Backpack[playerid][Ammo] = baseAmmo;
            format(szString, sizeof(szString),
                   "Has obtenido %d paquete%s de municion de la zona de suministros.",
                   baseAmmo, baseAmmo == 1 ? "" : "s");
            SendWZMessage(playerid, COLOR_GREEN, szString);
            
            // Update cooldown timer only after successfully giving supplies
            LastSupplyUse[playerid][zone] = GetTickCount();
        }
    }
    
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    // Reset supply cooldown on spawn for all zones
    for (new i = 0; i < MAX_ZONES; i++)
    {
        LastSupplyUse[playerid][i] = 0;
    }
    return 1;
}

hook OnPlayerConnect(playerid)
{
    // Initialize supply cooldown for all zones
    for (new i = 0; i < MAX_ZONES; i++)
    {
        LastSupplyUse[playerid][i] = 0;
    }
    return 1;
}

