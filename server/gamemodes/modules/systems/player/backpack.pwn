#include <pp-hooks>

enum E_BACKPACK
{
    Medkit,
    Ammo,
    Plates,
}

new Backpack[MAX_PLAYERS][E_BACKPACK];

#define SCALE_FACTOR             0.75   // 75 % del hueco libre
#define MIN_BONUS_PER_WEAPON        5   // nunca dar menos de 5 balas
#define MAX_GIVE_LIMIT         0x3FFF   // limite interno SA-MP ~ 16383

new bool:IsPlating[MAX_PLAYERS];
#define PLATE_DELAY_MS     1500

new medkitTimer[MAX_PLAYERS];

/* --------------------------------------------------------------
 *  Use helpers — called from backpack_cef.pwn and KEY_NO hotkey.
 *  Return true on success so CEF can decide whether to leave the UI.
 * -------------------------------------------------------------- */

stock bool:Backpack_IsMedkitBusy(playerid)
{
    return medkitTimer[playerid] != 0;
}

stock bool:Backpack_UseMedkit(playerid)
{
    if (!Backpack[playerid][Medkit])
    {
        SendClientMessage(playerid, -1, "No tienes botiquines.");
        return false;
    }

    Backpack[playerid][Medkit]--;
    TogglePlayerControllable(playerid, 0);
    ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 0, 0, 0, 0, 0);
    PlayerPlaySound(playerid, 20802, 0.0, 0.0, 0.0);

    if (medkitTimer[playerid] != 0)
        KillTimer(medkitTimer[playerid]);

    medkitTimer[playerid] = SetTimerEx("UseMedkit", 3000, false, "i", playerid);
    return true;
}

stock bool:Backpack_UseAmmo(playerid)
{
    if (!Backpack[playerid][Ammo])
    {
        SendClientMessage(playerid, -1, "No tienes municion.");
        return false;
    }

    new totalBonus = 0;
    new weapons[13][2];
    new E_CLASSES:classid = E_CLASSES:Player[playerid][Class];

    for (new slot = 0; slot <= 12; slot++)
    {
        GetPlayerWeaponData(playerid, slot, weapons[slot][0], weapons[slot][1]);

        new weaponid = weapons[slot][0];
        new ammo     = weapons[slot][1];
        if (weaponid == 0 || ammo == 0) continue;

        new maxCap = GetMaxAmmo(classid, weaponid);
        if (maxCap == 0 || ammo >= maxCap) continue;

        new bonus = floatround((maxCap - ammo) * SCALE_FACTOR);
        if (bonus < MIN_BONUS_PER_WEAPON) bonus = MIN_BONUS_PER_WEAPON;
        if (bonus > MAX_GIVE_LIMIT)       bonus = MAX_GIVE_LIMIT;

        GivePlayerWeapon(playerid, weaponid, bonus);
        totalBonus += bonus;
    }

    if (totalBonus == 0)
    {
        SendClientMessage(playerid, -1, "{FFFF00}[MOCHILA]: Tus armas ya estan llenas.");
        return false;
    }

    Backpack[playerid][Ammo]--;

    format(szString, sizeof szString,
           "{00FF00}[MOCHILA]: Recargaste tus armas (+%d balas en total).",
           totalBonus);
    SendClientMessage(playerid, -1, szString);
    PlayerPlaySound(playerid, 36401, 0.0, 0.0, 0.0);
    return true;
}

stock bool:StartPlating(playerid)
{
    Backpack[playerid][Plates]--;
    IsPlating[playerid] = true;

    // Same as KEY_NO hotkey: animation only, no TogglePlayerControllable freeze.
    ApplyAnimation(playerid, "UZI", "UZI_FIRE_POOR", 4.0, 0, 0, 0, 0, 1500);
    PlayerPlaySound(playerid, 5602, 0.0, 0.0, 0.0);

    SetTimerEx("FinishPlating", PLATE_DELAY_MS, false, "i", playerid);
    return true;
}

stock bool:Backpack_UsePlates(playerid)
{
    if (IsPlating[playerid])
    {
        SendWZMessage(playerid, COLOR_CRIMSON, "Ya te estas colocando una placa!");
        return false;
    }

    if (!Backpack[playerid][Plates])
    {
        SendWZMessage(playerid, COLOR_CRIMSON, "No tienes placas de armadura.");
        return false;
    }

    return StartPlating(playerid);
}

forward FinishPlating(playerid);
public  FinishPlating(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;

    IsPlating[playerid] = false;
    ClearAnimations(playerid);

    new Float:armour;
    GetPlayerArmour(playerid, armour);
    armour = (armour + 50.0 > 100.0) ? 100.0 : armour + 50.0;

    SetPlayerArmour(playerid, armour);
    SendWZMessage(playerid, COLOR_CRIMSON, "Has aplicado una placa de armadura (+50).");
    return 1;
}

forward UseMedkit(playerid);
public UseMedkit(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;

    medkitTimer[playerid] = 0;
    SetPlayerHealth(playerid, 100.0);
    TogglePlayerControllable(playerid, 1);
    ClearAnimations(playerid, 1);
    SendClientMessage(playerid, -1, "Has usado un botiquin");
    return 1;
}

hook OnPlayerPrepareDeath(playerid, animlib[32], animname[32], &anim_lock, &respawn_time)
{
    if (medkitTimer[playerid] != 0)
    {
        KillTimer(medkitTimer[playerid]);
        medkitTimer[playerid] = 0;
    }
    TogglePlayerControllable(playerid, true);
    ClearAnimations(playerid, 1);
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    if (medkitTimer[playerid] != 0)
    {
        KillTimer(medkitTimer[playerid]);
        medkitTimer[playerid] = 0;
    }
    TogglePlayerControllable(playerid, true);
    ClearAnimations(playerid, 1);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    if (medkitTimer[playerid] != 0)
    {
        KillTimer(medkitTimer[playerid]);
        medkitTimer[playerid] = 0;
    }
    return 1;
}
