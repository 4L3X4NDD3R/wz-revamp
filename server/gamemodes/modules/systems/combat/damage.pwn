#include <pp-hooks>

hook OnGameModeInit()
{
    SetDisableSyncBugs(true);

    SetWeaponDamage(WEAPON_SILENCED,    DAMAGE_TYPE_RANGE, 24.0, 21.0, 12.5);
    SetWeaponDamage(WEAPON_M4,          DAMAGE_TYPE_RANGE, 30.0, 44.0, 18.0);
    SetWeaponDamage(WEAPON_AK47,        DAMAGE_TYPE_RANGE, 28.0, 34.0, 16.0);
    // SetWeaponDamage(WEAPON_MP5,         DAMAGE_TYPE_RANGE , 20.0, 26.0, 16.5);
    SetWeaponDamage(WEAPON_SNIPER,      DAMAGE_TYPE_STATIC , 80.0);
    SetWeaponDamage(WEAPON_RIFLE,       DAMAGE_TYPE_STATIC , 44.0);
    SetWeaponDamage(WEAPON_SHOTGUN,     DAMAGE_TYPE_RANGE , 28.0, 4.0, 16.5, 8.5, 6.0);
    SetWeaponDamage(WEAPON_SHOTGSPA,    DAMAGE_TYPE_RANGE , 10.0, 4.0, 8.5, 8.5, 5.0);
    SetWeaponDamage(WEAPON_KNIFE,       DAMAGE_TYPE_STATIC , 43.0);
    SetWeaponDamage(WEAPON_VEHICLE_M4,  DAMAGE_TYPE_STATIC, 25.0);

    SetWeaponMaxRange(WEAPON_SILENCED,      3000.0);
    SetWeaponMaxRange(WEAPON_COLT45,        3000.0);
    SetWeaponMaxRange(WEAPON_M4,            3000.0);
    SetWeaponMaxRange(WEAPON_AK47,          3000.0);
    SetWeaponMaxRange(WEAPON_MP5,           3000.0);
    SetWeaponMaxRange(WEAPON_SNIPER,        3000.0);
    SetWeaponMaxRange(WEAPON_RIFLE,         3000.0);
    SetWeaponMaxRange(WEAPON_SHOTGUN,       3000.0);
    SetWeaponMaxRange(WEAPON_SHOTGSPA,      3000.0);
    SetWeaponMaxRange(WEAPON_MINIGUN,       3000.0);
    return 1;
}

hook OnPlayerDamage(&playerid, &Float:amount, &issuerid, &WEAPON:weapon, &bodypart)
{
    // prevent damage from hydra
    if (IsPlayerInAnyVehicle(issuerid) && GetVehicleModel(GetPlayerVehicleID(issuerid)) == 520)
    {
        if (weapon == WEAPON_VEHICLE_ROCKETLAUNCHER)
        {
            GameTextForPlayer(issuerid, "~r~No puedes dañar a otros jugadores con el Hydra", 5000, 6);
            return 0;
        }
    }
    // prevent damaging to rhino drivers, but allow explosion kills (vehicle self-destruct)
    if (weapon != WEAPON_EXPLOSION
        && IsPlayerInAnyVehicle(playerid) && GetVehicleModel(GetPlayerVehicleID(playerid)) == 432)
    {
        GameTextForPlayer(issuerid, "~r~No puedes dispararle al conductor de un Rhino", 5000, 6);
        return 0;
    }
    // prevent minigun damage
    if (weapon == WEAPON_MINIGUN)
    {
        if (!IsPlayerInAnyVehicle(playerid) && !IsAircraft(GetVehicleModel(GetPlayerVehicleID(playerid))))
        {
            GameTextForPlayer(issuerid, "~r~Ni lo intentes ;)", 3000, 6);
            return 0;
        }
    }
    // prevent rocketlauncher damage to on foot players
    if (weapon == WEAPON_ROCKETLAUNCHER) {
        if (!IsPlayerInAnyVehicle(playerid))
        {
            GameTextForPlayer(playerid, "~r~No puedes dispararle a otros jugadores con el lanzacohetes", 5000, 6);
            return 0;
        }
    }
    return 1;
}

hook OnPlayerWeaponShot(playerid, weaponid, hittype, hitid, Float:fX, Float:fY, Float:fZ)
{
    if (weaponid == WEAPON_MINIGUN && hittype == BULLET_HIT_TYPE_VEHICLE && IsValidVehicle(hitid))
    {
        if (!IsAircraft(GetVehicleModel(hitid)))
        {
            GameTextForPlayer(playerid, "~r~Ni lo intentes ;)", 3000, 6);
            return 0;   // cancela el impacto ? sin daño
        }
    }
    if ((22 <= weaponid <= 33) && hittype == BULLET_HIT_TYPE_PLAYER)
    {
        new Float:fOriginX, Float:fOriginY, Float:fOriginZ, Float:fHitPosX, Float:fHitPosY, Float:fHitPosZ;
        GetPlayerLastShotVectors(playerid, fOriginX, fOriginY, fOriginZ, fHitPosX, fHitPosY, fHitPosZ);
        new Float:length = VectorSize(fOriginX - fHitPosX, fOriginY - fHitPosY, fOriginZ - fHitPosZ);
        new Float:rangeCap = WD_GetWeaponRangeCap(weaponid);

        if (length > rangeCap)
        {
            new Float:damage = WD_GetDefaultWeaponDamage(weaponid);
            SetTimerEx("FakeWeaponShot", 10, false, "ddfd", playerid, hitid, damage, weaponid);
        }
    }
    return 1;
}

forward FakeWeaponShot(playerid, hitid, damage, weaponid);
public FakeWeaponShot(playerid, hitid, damage, weaponid)
{
    CallRemoteFunction("OnPlayerGiveDamage", "ddfdd", playerid, hitid, damage, weaponid, 3);
    CallRemoteFunction("OnPlayerTakeDamage", "ddfdd", hitid, playerid, damage, weaponid, 3);
    return 1;
}
