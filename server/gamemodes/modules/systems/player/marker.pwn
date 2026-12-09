#include <pp-hooks>

#define INVALID_LABEL Text3D:-1
#define INVALID_ICON -1
new MapIcons[MAX_PLAYERS];
new Text3D:Labels[MAX_PLAYERS];
new Timers[MAX_PLAYERS];

hook OnGameModeInit()
{
    for (new i = 0; i < MAX_PLAYERS; i++)
    {
        Labels	[i] = INVALID_LABEL;
        Timers[i] = INVALID_TIMER;
        MapIcons[i] = INVALID_ICON;
    }
    return 1;
}

forward RemoveLabelAndIconForClan(playerid);
public RemoveLabelAndIconForClan(playerid)
{
    if (!IsPlayerConnected(playerid))
    {
        return 0;
    }

    if (Labels[playerid] != INVALID_LABEL)
    {
        DestroyDynamic3DTextLabel(Labels[playerid]);
        Labels[playerid] = INVALID_LABEL;
        printf("Label eliminado para el jugador %d", playerid);
    }

    if (MapIcons[playerid] != INVALID_ICON)
    {
        RemovePlayerMapIcon(playerid, 0);
        MapIcons[playerid] = INVALID_ICON;
        printf("icono eliminado para el jugador %d", playerid);
    }

    if (Timers[playerid] != INVALID_TIMER)
    {
        Timers[playerid] = INVALID_TIMER;
    }

    return 1;
}

MarkTargetWithLabel(playerid)
{
    new Float:fPX, Float:fPY, Float:fPZ,
        Float:fVX, Float:fVY, Float:fVZ,
        Float:object_x, Float:object_y, Float:object_z;

    const Float:fScale = 1000.0;

    new Float:tgX, Float:tgY, Float:tgZ;
    new ray = 0;

    GetPlayerCameraPos(playerid, fPX, fPY, fPZ);
    GetPlayerCameraFrontVector(playerid, fVX, fVY, fVZ);

    object_x = fPX + floatmul(fVX, fScale);
    object_y = fPY + floatmul(fVY, fScale);
    object_z = fPZ + floatmul(fVZ, fScale);

    ray = CA_RayCastLine(fPX, fPY, fPZ, object_x, object_y, object_z, tgX, tgY, tgZ);

    if (ray)
    {
        GetPlayerName(playerid, szName, sizeof(szName));

        format(szString, sizeof(szString), "{E53935}OBJETIVO MARCADO\n{FFFFFF}%s", szName);


        for (new i = 0; i < MAX_PLAYERS; i++)
        {
            if (IsPlayerConnected(i) && PlayerClan[i][ClanID] == PlayerClan[playerid][ClanID])
            {
                if (Labels[i] != INVALID_LABEL)
                {
                    DestroyDynamic3DTextLabel(Labels[i]);
                    Labels[i] = INVALID_LABEL;
                }

                Labels[i] = CreateDynamic3DTextLabel(
                                 szString,
                                 0xFFFFFFAA,
                                 tgX, tgY, tgZ,
                                 1000.0,
                                 INVALID_PLAYER_ID,
                                 INVALID_VEHICLE_ID,
                                 0,
                                 GetPlayerVirtualWorld(i),
                                 GetPlayerInterior(i),
                                 i,
                                 1000.0,
                                 -1,
                                 0
                             );

                if (Labels[i] == INVALID_LABEL)
                {
                    printf("Error al crear el label para el jugador %d.", i);
                }

                if (MapIcons[i] != INVALID_ICON)
                {
                    RemovePlayerMapIcon(i, MapIcons[i]);
                    MapIcons[i] = INVALID_ICON;
                }

                MapIcons[i] = SetPlayerMapIcon(i, 0, tgX, tgY, tgZ, 19, 0, MAPICON_GLOBAL);

                format(szString2, sizeof(szString2), "%s {FFFFFF}ha marcado un objetivo", szName);
                SendClientMessage(i, 0xE53935, szString2);

                PlayerPlaySound(i, 1138, 0.0, 0.0, 0.0);

                if (Timers[i] != INVALID_TIMER)
                {
                    KillTimer(Timers[i]);
                    Timers[i] = INVALID_TIMER;
                }

                Timers[i] = SetTimerEx("RemoveLabelAndIconForClan", 15000, false, "i", i);
            }
        }

        printf("Labels e  conos creados en X: %.2f, Y: %.2f, Z: %.2f por %s", tgX, tgY, tgZ, szName);
    }
    else
    {
        SendClientMessage(playerid, 0xFF0000AA, "No se encontro ningun objetivo.");
    }

    return 1;
}

// Detectar cuando se presiona una tecla para ejecutar el raycast6
hook OnPlayerKeyStateChange(playerid, KEY:newkeys, KEY:oldkeys)
{
    if ((newkeys & KEY_YES) && !(oldkeys & KEY_YES))
    {
        if (IsPlayerAiming(playerid) && GetPlayerWeapon(playerid) == WEAPON_SNIPER)
        {
            MarkTargetWithLabel(playerid);
        }
    }
    return 1;
}
