#include <pp-hooks>

#define MORTAR_CHARGES       2
#define MORTAR_MAX_RANGE     350.0
#define MORTAR_RADIUS        50.0
#define MORTAR_SHELL_HEIGHT  150.0
#define MORTAR_SHELL_SPEED   30.0
#define MORTAR_TUBE_MODEL    2064
#define MORTAR_SHELL_MODEL   1636

new MortarCharges[MAX_PLAYERS];
new bool:MortarMarked[MAX_PLAYERS];
new bool:MortarFiring[MAX_PLAYERS];
new Float:MortarMarkX[MAX_PLAYERS];
new Float:MortarMarkY[MAX_PLAYERS];
new Float:MortarMarkZ[MAX_PLAYERS];
new Float:MortarImpactX[MAX_PLAYERS];
new Float:MortarImpactY[MAX_PLAYERS];
new Float:MortarImpactZ[MAX_PLAYERS];
new MortarTube[MAX_PLAYERS];
new MortarShell[MAX_PLAYERS];
new MortarFlightTimer[MAX_PLAYERS];

forward MortarImpact(playerid);

stock Mortar_ClearMark(playerid)
{
    if (MortarFiring[playerid])
        return;

    MortarMarked[playerid] = false;
    if (IsPlayerConnected(playerid))
        DisablePlayerCheckpoint(playerid);
}

stock Mortar_DestroyObjects(playerid)
{
    if (IsValidDynamicObject(MortarTube[playerid]))
        DestroyDynamicObject(MortarTube[playerid]);
    MortarTube[playerid] = 0;

    if (IsValidDynamicObject(MortarShell[playerid]))
        DestroyDynamicObject(MortarShell[playerid]);
    MortarShell[playerid] = 0;
}

stock Mortar_StopFlight(playerid)
{
    if (MortarFlightTimer[playerid])
    {
        KillTimer(MortarFlightTimer[playerid]);
        MortarFlightTimer[playerid] = 0;
    }
}

// Drops an in-flight shot and restores charges. Used on death and disconnect.
stock Mortar_Reset(playerid, bool:restoreCharges)
{
    new bool:wasFiring = MortarFiring[playerid];

    Mortar_StopFlight(playerid);
    MortarFiring[playerid] = false;
    Mortar_DestroyObjects(playerid);
    Mortar_ClearMark(playerid);

    if (wasFiring && IsPlayerConnected(playerid))
        ClearAnimations(playerid, 1);

    if (restoreCharges)
        MortarCharges[playerid] = MORTAR_CHARGES;
}

// Releases the player after the shell lands. Does not refund the spent charge.
stock Mortar_EndShot(playerid)
{
    MortarFiring[playerid] = false;
    Mortar_DestroyObjects(playerid);
    Mortar_ClearMark(playerid);

    if (!IsPlayerConnected(playerid))
        return;

    new Float:hp;
    GetPlayerHealth(playerid, hp);
    if (hp <= 0.0)
        return;

    ClearAnimations(playerid, 1);
    TogglePlayerControllable(playerid, 1);
}

stock Mortar_ApplyExplosion(playerid, Float:x, Float:y, Float:z)
{
    new killerName[MAX_PLAYER_NAME];
    new bool:hasEnemyKill = false;
    new bool:hasAllyKill = false;

    GetPlayerName(playerid, killerName, sizeof killerName);
    CreateExplosion(x, y, z, 12, MORTAR_RADIUS);

    foreach (new i : Player)
    {
        if (!IsPlayerConnected(i))
            continue;

        new Float:distance = GetPlayerDistanceFromPoint(i, x, y, z);
        if (distance >= MORTAR_RADIUS)
            continue;
        if (Perks_IsExplosiveImmune(i))
            continue;

        new Float:hp;
        GetPlayerHealth(i, hp);
        if (hp <= 0.0)
            continue;

        new Float:damage = MORTAR_RADIUS - distance;
        if (hp - damage > 0.0)
        {
            SetPlayerHealth(i, hp - damage);
            SendWZMessage(i, COLOR_CRIMSON, "Has sido herido por un mortero.");
            continue;
        }

        SetPlayerHealth(i, 0.0);

        if (i != playerid)
        {
            if (strcmp(PlayerClan[i][ClanID], PlayerClan[playerid][ClanID], true) != 0)
            {
                SendDeathMessage(playerid, i, 51);
                hasEnemyKill = true;
                SetPlayerScore(playerid, GetPlayerScore(playerid) + 1);
                GivePlayerMoney(playerid, 100);
                CallingCards_OnMoneyChanged(playerid);

                format(szString, sizeof szString, "{FFCC00}[WZ]: {FFFFFF}Has sido abatido por un mortero de {FFCC00}%s", killerName);
                SendClientMessage(i, -1, szString);
            }
            else
            {
                hasAllyKill = true;
                SetPlayerScore(playerid, GetPlayerScore(playerid) - 1);
                GivePlayerMoney(playerid, -100);
                CallingCards_OnMoneyChanged(playerid);
            }
        }

        if (IsPlayerInAnyVehicle(i))
        {
            RemovePlayerFromVehicle(i);
            SpawnPlayer(i);
        }
    }

    if (!IsPlayerConnected(playerid))
        return;

    if (hasEnemyKill)
        ShowEnemyDown(playerid, true);
    else if (hasAllyKill)
        ShowEnemyDown(playerid, false);
}

hook OnGameModeInit()
{
    for (new i = 0; i < MAX_PLAYERS; i++)
        MortarCharges[i] = MORTAR_CHARGES;
    return 1;
}

hook OnPlayerConnect(playerid)
{
    Mortar_Reset(playerid, true);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    Mortar_Reset(playerid, false);
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    #pragma unused killerid, reason
    Mortar_Reset(playerid, true);
    return 1;
}

hook OnPlayerClickMap(playerid, Float:fX, Float:fY, Float:fZ)
{
    if (Player[playerid][Class] != CLASS_ENGINEER)
        return 1;

    if (MortarFiring[playerid])
        return SendWZMessage(playerid, COLOR_CRIMSON, "Espera a que caiga el mortero.");

    new Float:hp;
    GetPlayerHealth(playerid, hp);
    if (hp <= 0.0)
        return 1;

    if (IsPlayerInAnyVehicle(playerid))
        return SendWZMessage(playerid, COLOR_CRIMSON, "No puedes marcar un mortero desde un vehiculo.");

    if (GetPlayerInterior(playerid) != 0)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No puedes marcar un mortero en un interior.");

    if (MortarCharges[playerid] <= 0)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No te quedan morteros. Se reponen al morir.");

    if (GetPlayerDistanceFromPoint(playerid, fX, fY, fZ) > MORTAR_MAX_RANGE)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Estas demasiado lejos del objetivo.");

    MortarMarked[playerid] = true;
    MortarMarkX[playerid] = fX;
    MortarMarkY[playerid] = fY;
    MortarMarkZ[playerid] = fZ;
    SetPlayerCheckpoint(playerid, fX, fY, fZ, 3.0);

    format(szString, sizeof szString, "Objetivo marcado. Usa {FF5555}/mor {FFFFFF}para disparar. Restantes: %d/%d",
           MortarCharges[playerid], MORTAR_CHARGES);
    SendWZMessage(playerid, COLOR_GREEN, szString);
    return 1;
}

CMD:mor(playerid, params[])
{
    #pragma unused params

    if (Player[playerid][Class] != CLASS_ENGINEER)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Solo los ingenieros pueden usar el mortero. (/cc)");

    if (MortarFiring[playerid])
        return SendWZMessage(playerid, COLOR_CRIMSON, "Espera a que caiga el mortero.");

    new Float:hp;
    GetPlayerHealth(playerid, hp);
    if (hp <= 0.0)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No puedes disparar con 0 de vida.");

    if (IsPlayerInAnyVehicle(playerid))
        return SendWZMessage(playerid, COLOR_CRIMSON, "No puedes disparar el mortero desde un vehiculo.");

    if (GetPlayerInterior(playerid) != 0)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No puedes disparar el mortero en un interior.");

    if (MortarCharges[playerid] <= 0)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No te quedan morteros. Se reponen al morir.");

    if (!MortarMarked[playerid])
        return SendWZMessage(playerid, COLOR_CRIMSON, "Marca un objetivo en el mapa antes de disparar.");

    if (GetPlayerDistanceFromPoint(playerid, MortarMarkX[playerid], MortarMarkY[playerid], MortarMarkZ[playerid]) > MORTAR_MAX_RANGE)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Estas demasiado lejos del objetivo.");

    new Float:x, Float:y, Float:z, Float:angle;
    GetPlayerPos(playerid, x, y, z);
    GetPlayerFacingAngle(playerid, angle);

    new Float:groundZ;
    CA_FindZ_For2DCoord(MortarMarkX[playerid], MortarMarkY[playerid], groundZ);
    if (groundZ == 0.0)
        groundZ = MortarMarkZ[playerid];

    MortarImpactX[playerid] = MortarMarkX[playerid];
    MortarImpactY[playerid] = MortarMarkY[playerid];
    MortarImpactZ[playerid] = groundZ;

    MortarCharges[playerid]--;
    MortarFiring[playerid] = true;

    MortarTube[playerid] = CreateDynamicObject(
        MORTAR_TUBE_MODEL,
        x + 2.0 * floatcos(90.0 + angle, degrees),
        y + 2.0 * floatsin(90.0 - angle, degrees),
        z - 0.5,
        0.0, 0.0, angle + 180.0);

    MortarShell[playerid] = CreateDynamicObject(
        MORTAR_SHELL_MODEL,
        MortarImpactX[playerid],
        MortarImpactY[playerid],
        groundZ + MORTAR_SHELL_HEIGHT,
        0.0, 0.0, 0.0);
    MoveDynamicObject(
        MortarShell[playerid],
        MortarImpactX[playerid],
        MortarImpactY[playerid],
        groundZ,
        MORTAR_SHELL_SPEED);

    TogglePlayerControllable(playerid, 0);
    ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 1, 1, 1, 1, 0, 1);

    new flightMs = floatround((MORTAR_SHELL_HEIGHT / MORTAR_SHELL_SPEED) * 1000.0);
    MortarFlightTimer[playerid] = SetTimerEx("MortarImpact", flightMs, false, "i", playerid);

    format(szString, sizeof szString, "Mortero lanzado. Restantes: %d/%d", MortarCharges[playerid], MORTAR_CHARGES);
    SendWZMessage(playerid, COLOR_GREEN, szString);
    return 1;
}

public MortarImpact(playerid)
{
    MortarFlightTimer[playerid] = 0;

    if (!MortarFiring[playerid])
        return 1;

    if (!IsPlayerConnected(playerid))
    {
        MortarFiring[playerid] = false;
        Mortar_DestroyObjects(playerid);
        return 1;
    }

    Mortar_ApplyExplosion(playerid, MortarImpactX[playerid], MortarImpactY[playerid], MortarImpactZ[playerid]);

    if (MortarFiring[playerid])
        Mortar_EndShot(playerid);
    return 1;
}
