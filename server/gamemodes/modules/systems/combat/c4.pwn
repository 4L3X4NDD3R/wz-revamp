#include <pp-hooks>

#define MAX_C4 5

enum E_C4
{
    Float:c4_x,
    Float:c4_y,
    Float:c4_z,
    c4_object
};

new C4Data[MAX_PLAYERS][MAX_C4][E_C4];
new C4Count[MAX_PLAYERS];

hook OnGameModeInit()
{
    for (new i = 0; i < MAX_PLAYERS; i++)
    {
        C4Count[i] = 0;
        for (new j = 0; j < MAX_C4; j++)
        {
            C4Data[i][j][c4_x] = 9999.0;
            C4Data[i][j][c4_y] = 9999.0;
            C4Data[i][j][c4_z] = 9999.0;
            C4Data[i][j][c4_object] = 0;
        }
    }
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    ResetPlayerC4(playerid);
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    #pragma unused killerid, reason
    ResetPlayerC4(playerid);
    return 1;
}

stock ResetPlayerC4(playerid)
{
    for (new i = 0; i < C4Count[playerid]; i++)
    {
        if (C4Data[playerid][i][c4_object] != 0)
            DestroyDynamicObject(C4Data[playerid][i][c4_object]);
    }
    C4Count[playerid] = 0;
}

CMD:c4(playerid, params[])
{
    if (GetPlayerHealth(playerid) <= 0.0)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No puedes colocar con 0 de vida.");
    if (GetPlayerInterior(playerid) == 1)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No puedes colocar C4 en un interior.");
    if (IsPlayerInAnyVehicle(playerid))
        return SendWZMessage(playerid, COLOR_CRIMSON, "No puedes poner C4 mientras estas en un vehiculo.");
    if (C4Count[playerid] >= MAX_C4)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Solo puedes poner 5 C4.");

    new slot = C4Count[playerid];
    C4Count[playerid]++;

    new Float:x, Float:y, Float:z;
    GetPlayerPos(playerid, x, y, z);

    C4Data[playerid][slot][c4_x] = x;
    C4Data[playerid][slot][c4_y] = y;
    C4Data[playerid][slot][c4_z] = z;
    C4Data[playerid][slot][c4_object] = CreateDynamicObject(363, x, y, z - 0.9, -90.0, 0.0, 0.0);

    ApplyAnimation(playerid, "BOMBER", "BOM_Plant", 4.1, 0, 0, 0, 0, 0);

    foreach (new i:Player)
    {
        if (IsPlayerInRangeOfPoint(i, 5.0, x, y, z))
        {
            PlayerPlaySound(i, 45400, x, y, z);
        }
    }
    SendWZMessage(playerid, COLOR_GREEN, "C4 plantado, usa {FF0000}/dc4 {BDBDBD}para detonarlos!");
    return 1;
}

CMD:dc4(playerid, params[])
{
    if (C4Count[playerid] <= 0)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes C4 plantado.");

    new killerName[24], bool:playerKilled[MAX_PLAYERS];
    GetPlayerName(playerid, killerName, sizeof(killerName));

    for (new i = 0; i < MAX_PLAYERS; i++) playerKilled[i] = false;

    // Verificar que no se detone encima
    for (new i = 0; i < C4Count[playerid]; i++)
    {
        if (IsPlayerInRangeOfPoint(playerid, 5.0,
                                   C4Data[playerid][i][c4_x],
                                   C4Data[playerid][i][c4_y],
                                   C4Data[playerid][i][c4_z]))
        {
            return SendWZMessage(playerid, -1, "No puedes detonarte con el C4.");
        }
    }

    new bool:hasEnemyKill = false;
    new bool:hasAllyKill = false;
    
    for (new i = 0; i < C4Count[playerid]; i++)
    {
        new Float:x = C4Data[playerid][i][c4_x];
        new Float:y = C4Data[playerid][i][c4_y];
        new Float:z = C4Data[playerid][i][c4_z];

        CreateExplosion(x, y, z, 3, 3);
        DestroyDynamicObject(C4Data[playerid][i][c4_object]);

        for (new a = 0; a < MAX_PLAYERS; a++)
        {
            if (!IsPlayerConnected(a)) continue;
            if (!IsPlayerInRangeOfPoint(a, 5.0, x, y, z)) continue;
            if (a == playerid || playerKilled[a]) continue;
            if (Perks_IsExplosiveImmune(a)) continue;

            if (strcmp(PlayerClan[a][ClanID], PlayerClan[playerid][ClanID], true) != 0)
            {
                SetPlayerHealth(a, 0.0);
                SendDeathMessage(playerid, a, 51);
                hasEnemyKill = true;
                SetPlayerScore(playerid, GetPlayerScore(playerid) + 1);
                GivePlayerMoney(playerid, 100);
                CallingCards_OnMoneyChanged(playerid);

                format(szString, sizeof(szString), "{FFCC00}[WZ]: {FFFFFF}Has sido abatido por un C4 de {FFCC00}%s", killerName);
                SendClientMessage(a, -1, szString);
            }
            else
            {
                SetPlayerHealth(a, 0.0);
                hasAllyKill = true;
                SetPlayerScore(playerid, GetPlayerScore(playerid) - 1);
                GivePlayerMoney(playerid, GetPlayerMoney(playerid) - 100);
                CallingCards_OnMoneyChanged(playerid);
            }

            if (IsPlayerInAnyVehicle(a))
            {
                RemovePlayerFromVehicle(a);
                SpawnPlayer(a);
            }
            playerKilled[a] = true;
        }
    }
    
    // Show textdraw only once per detonation (enemy takes priority)
    if (hasEnemyKill)
    {
        ShowEnemyDown(playerid, true);
    }
    else if (hasAllyKill)
    {
        ShowEnemyDown(playerid, false);
    }

    C4Count[playerid] = 0;
    SendWZMessage(playerid, COLOR_GREEN, "C4 detonado.");
    PlayerPlaySound(playerid, 45400, 0.0, 0.0, 0.0);
    return 1;
}