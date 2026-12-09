#include <pp-hooks>

#include <colandreas>

#define MAX_BOMBS       100
#define MAX_NORMAL      4
#define MAX_PRECISION   2
#define MAX_CHEMICAL    1

#define MAX_PRECISION_BURST 5
#define BURST_INTERVAL_MS   250

enum BOMB_TYPE
{
    BOMB_TYPE_NORMAL,
    BOMB_TYPE_PRECISION,
    BOMB_TYPE_CHEMICAL,
};

enum E_BOMB_DATA
{
    BOMB_TYPE:Type,
    Float:X,
    Float:Y,
    Float:Z,
    Float:Speed,
    Owner,
    ObjectID
};

new BombData[MAX_BOMBS][E_BOMB_DATA];
new BombCount = 0;

new BombTypeSelected[MAX_PLAYERS];
new BombCountPlayer[MAX_PLAYERS];

new BombPrecisionBurst[MAX_PLAYERS];
new Timer:BombPrecisionTimer[MAX_PLAYERS];
new HitProtection[MAX_PLAYERS];

// ------------------------------------------------------------
// REABASTECIMIENTO
// ------------------------------------------------------------
CMD:rb(playerid, params[])
{
    new bool:canReplenish = false;

    if (PlayerClan[playerid][ClanID] > 0)
    {
        if (IsPlayerInRangeOfPoint(
                    playerid, 100.0,
                    PlayerClan[playerid][ClanSpawnX],
                    PlayerClan[playerid][ClanSpawnY],
                    PlayerClan[playerid][ClanSpawnZ]))
        {
            canReplenish = true;
        }
        else if (IsPlayerInOwnVehicleZone(playerid))
        {
            canReplenish = true;
        }
    }
    else
    {
        if (IsPlayerInRangeOfPoint(playerid, 100.0,
                                   2026.8955, 1007.7667, 10.8203))
            canReplenish = true;
    }

    if (!canReplenish)
        return SendClientMessage(playerid, 0xFF0000FF,
                                 "Debes estar en una base o zona de tu clan para reabastecerte de bombas.");

    TogglePlayerControllable(playerid, 0);
    SetTimerEx("EnableControlAfterReplenish", 5000, false, "i", playerid);
    GameTextForPlayer(playerid, "~g~Reabastecimiento en progreso...", 5000, 3);

    return 1;
}

forward EnableControlAfterReplenish(playerid);
public EnableControlAfterReplenish(playerid)
{
    TogglePlayerControllable(playerid, 1);
    GameTextForPlayer(playerid, "~g~Reabastecimiento completado.", 3000, 3);
    BombCountPlayer[playerid] = 0;
    CallLocalFunction("ReloadAirdropSupply", "i", playerid);
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    HitProtection[playerid] = false;
    BombCountPlayer[playerid] = 0;
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    HitProtection[playerid] = false;
    return 1;
}

// ------------------------------------------------------------
// KEY EVENT -> Lanzar bomba
// ------------------------------------------------------------
hook OnPlayerKeyStateChange(playerid, KEY:newkeys, KEY:oldkeys)
{
    if (newkeys & KEY_NO && !(oldkeys & KEY_NO))
    {
        if (IsPlayerInAnyVehicle(playerid))
        {
            new modelid = GetVehicleModel(GetPlayerVehicleID(playerid));

            // model 592 (Andromada) is handled by the airdrop system
            if (modelid != 476 && modelid != 553)
                return 1;

            switch (modelid)
            {
                case 476: BombTypeSelected[playerid] = BOMB_TYPE_NORMAL;
                case 553: BombTypeSelected[playerid] = BOMB_TYPE_PRECISION;
            }

            if (!CanVehicleDropBomb(playerid))
                return SendClientMessage(playerid, 0xFF0000FF, "No puedes lanzar bombas con este vehiculo.");

            if (!RandomMode[playerid] && !CanPlayerDropBomb(playerid))
                return SendClientMessage(playerid, 0xFF0000FF, "Solo pilotos de combate con especialidades activadas pueden lanzar bombas. (/cc)");

            if (BombTypeSelected[playerid] == BOMB_TYPE_NORMAL &&
                    BombCountPlayer[playerid] >= MAX_NORMAL)
            {
                WzHudBlockedKind[playerid] = 3;
                WzHudBlockedAt[playerid] = GetTickCount();
                return SendClientMessage(playerid, 0xFF0000FF, "Solo puedes lanzar cuatro bombas normales por reabastecimiento. /rb");
            }

            if (BombTypeSelected[playerid] == BOMB_TYPE_CHEMICAL &&
                    BombCountPlayer[playerid] >= MAX_CHEMICAL)
                return SendClientMessage(playerid, 0xFF0000FF, "Solo puedes lanzar una bomba quimica por reabastecimiento. /rb");

            new Float:pos[3], Float:groundZ;
            GetPlayerPos(playerid, pos[0], pos[1], pos[2]);
            CA_FindZ_For2DCoord(pos[0], pos[1], groundZ);

            new Float:height = pos[2] - groundZ;
            if (height < 50.0)
            {
                WzHudBlockedKind[playerid] = 1;
                WzHudBlockedMin[playerid] = 50;
                WzHudBlockedAt[playerid] = GetTickCount();
                format(szString, sizeof szString,
                       "Tienes que subir al menos %.2f metros mas para poder lanzar bombas.",
                       50.0 - height);
                return SendClientMessage(playerid, 0xFF0000FF, szString);
            }

            DropBomb(playerid);
        }
    }
    return 1;
}

// Bombs a Rustler still has before /rb (the HUD shows it); -1 = no counter (other models).
stock Bomb_HudRemaining(playerid, modelid)
{
    if (modelid != 476)
        return -1;
    new left = MAX_NORMAL - BombCountPlayer[playerid];
    return (left < 0) ? 0 : left;
}

// ------------------------------------------------------------
// DROP BOMB
// ------------------------------------------------------------
stock DropBomb(playerid)
{
    if (BombTypeSelected[playerid] == BOMB_TYPE_PRECISION)
    {
        LaunchPrecisionBurst(playerid);
        return 1;
    }

    new Float:x, Float:y, Float:z;
    GetVehiclePos(GetPlayerVehicleID(playerid), x, y, z);

    new Float:groundZ;
    CA_FindZ_For2DCoord(x, y, groundZ);

    new bombID = CreateDynamicObject(1636, x, y, z - 3.0, 0.0, 0.0, 0.0);
    MoveDynamicObject(bombID, x, y, groundZ, 25.0);

    BombData[BombCount][Type] = BombTypeSelected[playerid];
    BombData[BombCount][X] = x;
    BombData[BombCount][Y] = y;
    BombData[BombCount][Z] = z;
    BombData[BombCount][Speed] = 25.0;
    BombData[BombCount][Owner] = playerid;
    BombData[BombCount][ObjectID] = bombID;
    BombCount++;

    BombCountPlayer[playerid]++;

    // Falls from z - 3 to the ground at 25 m/s (MoveDynamicObject above).
    new fall = floatround((z - 3.0 - groundZ) / 25.0 * 1000.0);
    if (fall < 0)
        fall = 0;
    // WZ HUD notice; the chat line stays for players without it.
    if (!WzHud_BombDropped(playerid, 1, fall))
        SendClientMessage(playerid, 0xFFFFFF00, "Bomba lanzada.");
    return 1;
}

// ------------------------------------------------------------
// EXPLOSION
// ------------------------------------------------------------
public OnDynamicObjectMoved(objectid)
{
    for (new i = 0; i < BombCount; i++)
    {
        if (BombData[i][ObjectID] == objectid)
        {
            new Float:x, Float:y, Float:z;
            GetDynamicObjectPos(objectid, x, y, z);

            switch (BombData[i][Type])
            {
                case BOMB_TYPE_NORMAL: CreateExplosion(x, y, z, 2, 10.0);
                case BOMB_TYPE_PRECISION: CreateExplosion(x, y, z, 2, 8.0);
                case BOMB_TYPE_CHEMICAL: CreateExplosion(x, y, z, 7, 20.0);
            }

            new killer = BombData[i][Owner];
            new bool:hasEnemyKill = false;
            new bool:hasAllyKill = false;
            
            for (new g = 0; g < MAX_PLAYERS; g++)
            {
                if (IsPlayerConnected(g) &&
                        !HitProtection[g] &&
                        !Perks_IsExplosiveImmune(g) &&
                        IsPlayerInRangeOfPoint(g, 8.0, x, y, z))
                {
                    if (killer != INVALID_PLAYER_ID)
                    {
                        HitProtection[g] = true;
                        SetPlayerHealth(g, 0.0);
                        if (strcmp(PlayerClan[killer][ClanID], PlayerClan[g][ClanID], true) != 0) {
                            SendDeathMessage(killer, g, 51);
                            hasEnemyKill = true;
                            SetPlayerScore(killer, GetPlayerScore(killer) + 1);
                            GivePlayerMoney(killer, 100);
                            CallingCards_OnMoneyChanged(killer);
                            GivePlayerMoney(g, -50);
                            CallingCards_OnMoneyChanged(g);
                        } else {
                            hasAllyKill = true;
                            SetPlayerScore(killer, GetPlayerScore(killer) - 1);
                            GivePlayerMoney(killer, -100);
                            CallingCards_OnMoneyChanged(killer);
                        }
                    }
                }
            }
            
            // Show textdraw only once per detonation (enemy takes priority)
            if (killer != INVALID_PLAYER_ID)
            {
                if (hasEnemyKill)
                {
                    ShowEnemyDown(killer, true);
                }
                else if (hasAllyKill)
                {
                    ShowEnemyDown(killer, false);
                }
            }

            DestroyDynamicObject(objectid);

            BombData[i] = BombData[BombCount - 1];
            BombCount--;
            break;
        }
    }
    return 1;
}

// ------------------------------------------------------------
// RAFAGA
// ------------------------------------------------------------
forward PrecisionBombTick(playerid);
public PrecisionBombTick(playerid)
{
    if (BombPrecisionBurst[playerid] >= MAX_PRECISION_BURST)
    {
        KillTimer(BombPrecisionTimer[playerid]);
        return 1;
    }

    if (!IsPlayerInAnyVehicle(playerid))
        return 1;

    new vehicleid = GetPlayerVehicleID(playerid);
    new Float:x, Float:y, Float:z;
    GetVehiclePos(vehicleid, x, y, z);

    new Float:groundZ;
    CA_FindZ_For2DCoord(x, y, groundZ);

    new bombID = CreateDynamicObject(1636, x, y, z - 3.0, 0.0, 0.0, 0.0);
    MoveDynamicObject(bombID, x, y, groundZ, 25.0);

    BombData[BombCount][Type] = BOMB_TYPE_PRECISION;
    BombData[BombCount][X] = x;
    BombData[BombCount][Y] = y;
    BombData[BombCount][Z] = z;
    BombData[BombCount][Speed] = 25.0;
    BombData[BombCount][Owner] = playerid;
    BombData[BombCount][ObjectID] = bombID;
    BombCount++;

    BombPrecisionBurst[playerid]++;

    if (BombPrecisionBurst[playerid] == 1)
    {
        BombCountPlayer[playerid]++;
        new fall = floatround((z - 3.0 - groundZ) / 25.0 * 1000.0);
        WzHud_BombDropped(playerid, 2, (fall < 0) ? 0 : fall);
    }

    return 1;
}

stock LaunchPrecisionBurst(playerid)
{
    BombPrecisionBurst[playerid] = 0;
    BombPrecisionTimer[playerid] = SetTimerEx("PrecisionBombTick", BURST_INTERVAL_MS, true, "i", playerid);
}

// ------------------------------------------------------------
// Vehicles allowed to drop bombs (bomber role only: Rustler, Andromada, Nevada)
// ------------------------------------------------------------
stock CanVehicleDropBomb(playerid)
{
    new modelid = GetVehicleModel(GetPlayerVehicleID(playerid));
    return (modelid == 476 || modelid == 553);
}

/* Combat pilot + rama aerea + specialties required to drop bombs */
stock CanPlayerDropBomb(playerid)
{
    return (Player[playerid][Class] == CLASS_PILOT && PlayerSubdivision[playerid][Type] == 1 && SpecialtiesEnabled);
}

stock GetBombName(type)
{
    switch (type)
    {
        case BOMB_TYPE_NORMAL: return "Normal";
        case BOMB_TYPE_PRECISION: return "Racimo";
        case BOMB_TYPE_CHEMICAL: return "Quimica";
    }
    return "Desconocido";
}
