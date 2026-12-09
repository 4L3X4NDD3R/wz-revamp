#include <pp-hooks>

#define PERK_ABILITY_KEY            KEY_CTRL_BACK
#define PERK_EFFECTS_TICK_MS        (1000)
#define PERK_SPAWN_APPLY_MS         (400)

#define PERK_WOLVERINE_DELAY_SECS   (4)
#define PERK_WOLVERINE_HEAL         (2.0)
#define PERK_TERRITORY_EVERY_SECS   (3)
#define PERK_TERRITORY_HEAL         (1.0)
#define PERK_PUNISHER_SECS          (15)
#define PERK_PUNISHER_COOLDOWN      (300)
#define PERK_LASTSTAND_HP           (20.0)
#define PERK_LASTSTAND_SECS         (5)
#define PERK_LASTSTAND_COOLDOWN     (120)
#define PERK_LASTSTAND_FACTOR       (0.6)
#define PERK_ADRENALINE_HEAL        (20.0)
#define PERK_HEALER_ARMOUR          (25.0)
#define PERK_PACK_MIN_MEMBERS       (5)
#define PERK_PACK_MAX_HEALTH        (120.0)
#define PERK_LONE_RADIUS            (60.0)
#define PERK_LONE_FACTOR            (1.1)

#define PERK_PASSIVE_COUNT          (3)

new PerkPunisherUntil[MAX_PLAYERS];
new PerkPunisherReadyAt[MAX_PLAYERS];
new PerkLastStandUntil[MAX_PLAYERS];
new PerkLastStandReadyAt[MAX_PLAYERS];
new PerkLastHurtAt[MAX_PLAYERS];
new PerkStillSince[MAX_PLAYERS];
new Float:PerkLastPos[MAX_PLAYERS][3];
new PerkTerritoryAt[MAX_PLAYERS];
new bool:PerkKevlarGiven[MAX_PLAYERS];
new bool:PerkPassiveOn[MAX_PLAYERS][PERK_PASSIVE_COUNT];
new PerkSpawnTimer[MAX_PLAYERS] = {-1, ...};
new gPerksEffectsTimer = -1;

forward Perks_EffectsTick();
forward Perks_ApplySpawn(playerid);

stock Perks_ResetEffects(playerid)
{
    PerkPunisherUntil[playerid] = 0;
    PerkPunisherReadyAt[playerid] = 0;
    PerkLastStandUntil[playerid] = 0;
    PerkLastStandReadyAt[playerid] = 0;
    PerkLastHurtAt[playerid] = 0;
    PerkStillSince[playerid] = 0;
    PerkTerritoryAt[playerid] = 0;
    PerkKevlarGiven[playerid] = false;
    for (new p = 0; p < PERK_PASSIVE_COUNT; p++)
        PerkPassiveOn[playerid][p] = false;
    return 1;
}

stock bool:Perks_IsPassiveActive(playerid, perk)
{
    new slot = perk - PERK_MANADA;
    if (slot < 0 || slot >= PERK_PASSIVE_COUNT || !PerkPlayerLoaded[playerid] || !Perks_IsEnabled())
        return false;
    return PerkPassiveOn[playerid][slot];
}

stock bool:Perks_IsExplosiveImmune(playerid)
{
    return Perks_HasEquipped(playerid, PERK_ANTI_EXPLOSIVOS);
}

stock bool:Perks_IsBulletWeapon(weapon)
{
    return (22 <= weapon <= 34) || weapon == 38;
}

stock bool:Perks_IsExplosiveWeapon(weapon)
{
    return weapon == 16 || weapon == 35 || weapon == 36 || weapon == 39 || weapon == 51;
}

stock bool:Perks_IsAlive(playerid)
{
    new PLAYER_STATE:ps = GetPlayerState(playerid);
    return ps == PLAYER_STATE_ONFOOT || ps == PLAYER_STATE_DRIVER || ps == PLAYER_STATE_PASSENGER;
}

stock Perks_Heal(playerid, Float:amount)
{
    new Float:hp, Float:maxHp = GetPlayerMaxHealth(playerid);
    GetPlayerHealth(playerid, hp);
    if (hp <= 0.0 || hp >= maxHp)
        return 0;
    hp += amount;
    if (hp > maxHp)
        hp = maxHp;
    SetPlayerHealth(playerid, hp);
    return 1;
}

stock bool:Perks_IsInOwnZone(playerid, clanid)
{
    for (new zone = 0; zone < MAX_ZONES; zone++)
    {
        if (ZoneData[zone][ClanID] == clanid && IsPlayerInGangZone(playerid, zone))
            return true;
    }
    return false;
}

stock Perks_UpdatePassives(playerid)
{
    new clanid = PlayerClan[playerid][ClanID];
    new active = 0;
    new bool:mateNear = false;

    if (clanid > 0)
    {
        if (!IsPlayerPlaytimeAfk(playerid))
            active++;

        new Float:x, Float:y, Float:z;
        GetPlayerPos(playerid, x, y, z);
        new world = GetPlayerVirtualWorld(playerid);

        foreach (new j : Player)
        {
            if (j == playerid || !Player[j][Logged] || PlayerClan[j][ClanID] != clanid)
                continue;
            if (!IsPlayerPlaytimeAfk(j))
                active++;
            if (!mateNear && GetPlayerVirtualWorld(j) == world && Perks_IsAlive(j)
                && GetPlayerDistanceFromPoint(j, x, y, z) < PERK_LONE_RADIUS)
                mateNear = true;
        }
    }

    PerkPassiveOn[playerid][PERK_MANADA - PERK_MANADA] = clanid > 0 && active >= PERK_PACK_MIN_MEMBERS;
    PerkPassiveOn[playerid][PERK_TERRITORIO - PERK_MANADA] = clanid > 0 && Perks_IsInOwnZone(playerid, clanid);
    PerkPassiveOn[playerid][PERK_LOBO_SOLITARIO - PERK_MANADA] = !mateNear;
    return 1;
}

stock Perks_GiveKevlarPlate(playerid)
{
    if (PerkKevlarGiven[playerid] || !Perks_HasEquipped(playerid, PERK_KEVLAR))
        return 0;
    PerkKevlarGiven[playerid] = true;
    Backpack[playerid][Plates]++;
    Perks_Msg(playerid, "Kevlar: recibiste una placa de armadura extra.");
    return 1;
}

stock Perks_OnEquipped(playerid, perk)
{
    if (perk == PERK_KEVLAR && Perks_IsAlive(playerid))
        Perks_GiveKevlarPlate(playerid);
    return 1;
}

stock Perks_ApplyKillEffects(killerid, victimid, weapon)
{
    #pragma unused victimid, weapon
    if (!Perks_IsAlive(killerid))
        return 0;

    if (Perks_HasEquipped(killerid, PERK_ADRENALINA))
        Perks_Heal(killerid, PERK_ADRENALINE_HEAL);

    if (Perks_HasEquipped(killerid, PERK_CARRONERO))
    {
        new current = _:GetPlayerWeapon(killerid);
        new ammo = 0;
        switch (current)
        {
            case 22, 23, 24: ammo = 17;
            case 25, 26, 27: ammo = 6;
            case 28, 29, 30, 31, 32: ammo = 30;
            case 33, 34: ammo = 5;
        }
        if (ammo > 0)
            GivePlayerWeapon(killerid, WEAPON:current, ammo);
    }
    return 1;
}

stock Perks_OnHealGiven(healerid, targetid)
{
    if (!Perks_HasEquipped(healerid, PERK_SANADOR))
        return 0;

    new Float:armour;
    GetPlayerArmour(targetid, armour);
    armour += PERK_HEALER_ARMOUR;
    if (armour > 100.0)
        armour = 100.0;
    SetPlayerArmour(targetid, armour);
    return 1;
}

stock Perks_TryPunisher(playerid)
{
    if (!Perks_HasEquipped(playerid, PERK_PUNISHER) || !Perks_IsAlive(playerid))
        return 0;

    new now = gettime(), line[96];
    if (PerkPunisherUntil[playerid] > now)
        return 0;
    if (PerkPunisherReadyAt[playerid] > now)
    {
        format(line, sizeof line, "Punisher en recarga: %d s.", PerkPunisherReadyAt[playerid] - now);
        Perks_Msg(playerid, line);
        return 0;
    }

    PerkPunisherUntil[playerid] = now + PERK_PUNISHER_SECS;
    PerkPunisherReadyAt[playerid] = now + PERK_PUNISHER_COOLDOWN;
    format(line, sizeof line, "~r~punisher~n~~w~inmune a las balas %d s", PERK_PUNISHER_SECS);
    GameTextForPlayer(playerid, line, 3000, 3);
    PlayerPlaySound(playerid, 1056, 0.0, 0.0, 0.0);
    return 1;
}

/* ------------------------------------------------------------------ */
/*  Damage                                                             */
/* ------------------------------------------------------------------ */

hook OnPlayerDamage(&playerid, &Float:amount, &issuerid, &WEAPON:weapon, &bodypart)
{
    if (!IsPlayerConnected(playerid))
        return 1;

    new w = _:weapon;
    new now = gettime();

    if (w == 54 && Perks_HasEquipped(playerid, PERK_IRON_BONES))
        return 0;
    if ((w == 37 || w == 18) && Perks_HasEquipped(playerid, PERK_HUMAN_TORCH))
        return 0;
    if (Perks_IsExplosiveWeapon(w) && Perks_HasEquipped(playerid, PERK_ANTI_EXPLOSIVOS))
        return 0;
    if (Perks_IsBulletWeapon(w) && PerkPunisherUntil[playerid] > now)
        return 0;

    if (issuerid != INVALID_PLAYER_ID && issuerid != playerid && IsPlayerConnected(issuerid))
    {
        if (w == 4 && Perks_HasEquipped(issuerid, PERK_CALI))
            amount *= 2.0;
        if (Perks_IsBulletWeapon(w) && Perks_HasEquipped(issuerid, PERK_JOHN_WICK))
        {
            if (22 <= w <= 24)
                amount *= 1.3;
            else
                amount *= 0.85;
        }
        if (w == 34 && Perks_HasEquipped(issuerid, PERK_CAITLYN))
            amount *= 1.25;
        if (Perks_IsPassiveActive(issuerid, PERK_LOBO_SOLITARIO))
            amount *= PERK_LONE_FACTOR;
    }

    if (Perks_HasEquipped(playerid, PERK_ULTIMO_ALIENTO))
    {
        if (PerkLastStandUntil[playerid] > now)
        {
            amount *= PERK_LASTSTAND_FACTOR;
        }
        else if (PerkLastStandReadyAt[playerid] <= now)
        {
            new Float:hp;
            GetPlayerHealth(playerid, hp);
            if (hp - amount < PERK_LASTSTAND_HP)
            {
                PerkLastStandUntil[playerid] = now + PERK_LASTSTAND_SECS;
                PerkLastStandReadyAt[playerid] = now + PERK_LASTSTAND_COOLDOWN;
                amount *= PERK_LASTSTAND_FACTOR;
                GameTextForPlayer(playerid, "~y~ultimo aliento", 2000, 3);
            }
        }
    }

    PerkLastHurtAt[playerid] = now;
    return 1;
}

/* ------------------------------------------------------------------ */
/*  Tick and spawn                                                     */
/* ------------------------------------------------------------------ */

public Perks_EffectsTick()
{
    if (!Perks_IsEnabled())
        return 1;

    new now = gettime();
    foreach (new i : Player)
    {
        if (!PerkPlayerLoaded[i] || !Perks_IsAlive(i))
            continue;

        Perks_UpdatePassives(i);

        if (PerkPunisherUntil[i] != 0 && PerkPunisherUntil[i] <= now)
        {
            PerkPunisherUntil[i] = 0;
            Perks_Msg(i, "Punisher termino.");
        }

        new Float:x, Float:y, Float:z;
        GetPlayerPos(i, x, y, z);
        new Float:dx = x - PerkLastPos[i][0], Float:dy = y - PerkLastPos[i][1], Float:dz = z - PerkLastPos[i][2];
        if ((dx * dx) + (dy * dy) + (dz * dz) > 0.04 || IsPlayerInAnyVehicle(i))
            PerkStillSince[i] = now;
        PerkLastPos[i][0] = x;
        PerkLastPos[i][1] = y;
        PerkLastPos[i][2] = z;

        if (Perks_HasEquipped(i, PERK_WOLVERINE)
            && now - PerkStillSince[i] >= PERK_WOLVERINE_DELAY_SECS
            && now - PerkLastHurtAt[i] >= PERK_WOLVERINE_DELAY_SECS)
            Perks_Heal(i, PERK_WOLVERINE_HEAL);

        if (Perks_IsPassiveActive(i, PERK_TERRITORIO) && now - PerkTerritoryAt[i] >= PERK_TERRITORY_EVERY_SECS)
        {
            PerkTerritoryAt[i] = now;
            Perks_Heal(i, PERK_TERRITORY_HEAL);
        }
    }
    return 1;
}

public Perks_ApplySpawn(playerid)
{
    PerkSpawnTimer[playerid] = -1;
    if (!IsPlayerConnected(playerid) || !PerkPlayerLoaded[playerid] || !Perks_IsAlive(playerid))
        return 0;

    Perks_UpdatePassives(playerid);
    if (Perks_IsPassiveActive(playerid, PERK_MANADA))
    {
        SetPlayerMaxHealth(playerid, PERK_PACK_MAX_HEALTH);
        SetPlayerHealth(playerid, PERK_PACK_MAX_HEALTH);
        Perks_Msg(playerid, "Manada: tu clan esta activo, spawneas con 120 de vida.");
    }
    else
    {
        SetPlayerMaxHealth(playerid, 100.0);
    }

    Perks_GiveKevlarPlate(playerid);
    return 1;
}

hook OnGameModeInit()
{
    if (gPerksEffectsTimer == -1)
        gPerksEffectsTimer = SetTimer("Perks_EffectsTick", PERK_EFFECTS_TICK_MS, true);
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    new now = gettime();
    PerkKevlarGiven[playerid] = false;
    PerkPunisherUntil[playerid] = 0;
    PerkLastStandUntil[playerid] = 0;
    PerkStillSince[playerid] = now;
    PerkLastHurtAt[playerid] = 0;
    GetPlayerPos(playerid, PerkLastPos[playerid][0], PerkLastPos[playerid][1], PerkLastPos[playerid][2]);

    if (PerkSpawnTimer[playerid] != -1)
        KillTimer(PerkSpawnTimer[playerid]);
    PerkSpawnTimer[playerid] = SetTimerEx("Perks_ApplySpawn", PERK_SPAWN_APPLY_MS, false, "i", playerid);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    if (PerkSpawnTimer[playerid] != -1)
    {
        KillTimer(PerkSpawnTimer[playerid]);
        PerkSpawnTimer[playerid] = -1;
    }
    return 1;
}

hook OnPlayerKeyStateChange(playerid, KEY:newkeys, KEY:oldkeys)
{
    if ((newkeys & PERK_ABILITY_KEY) && !(oldkeys & PERK_ABILITY_KEY) && !IsPlayerInAnyVehicle(playerid))
        Perks_TryPunisher(playerid);
    return 1;
}
