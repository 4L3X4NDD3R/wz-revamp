#include <pp-hooks>

CMD:crearzona(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3) return SendWZMessage(playerid, COLOR_CRIMSON, "Solo los administradores pueden crear zonas.");
    ResetZoneVariables(playerid);

    ShowZoneCreationTab(playerid);
    return 1;
}

stock ResetZoneVariables(playerid)
{
    TempZone[playerid][Name][0] = '\0';
    TempZone[playerid][ClanID] = -1;
    TempZone[playerid][Color] = '\0';
    TempZone[playerid][Type] = ZONE_TYPE_NONE;
    TempZone[playerid][GZID] = INVALID_GANG_ZONE;
    TempZone[playerid][MinX] = 0.0;
    TempZone[playerid][MinY] = 0.0;
    TempZone[playerid][MaxX] = 0.0;
    TempZone[playerid][MaxY] = 0.0;
    TempZone[playerid][CaptureTime] = ZCAP_TIME_MS;

    return 1;
}

stock ShowZoneCreationTab(playerid)
{
    yield 1;
    new listitem, inputtext[128];

    for (;;)
    {
        new str[512];
        new nameText[64], typeText[32];
        strunpack(nameText, TempZone[playerid][Name]);

        format(nameText, sizeof(nameText), "%s", strlen(nameText) ? nameText : "{AAAAAA}(sin definir)");

        new typeStr[32];
        switch (TempZone[playerid][Type])
        {
            case ZONE_TYPE_NORMAL: strcopy(typeStr, "Normal", sizeof typeStr);
            case ZONE_TYPE_MEDKIT: strcopy(typeStr, "Medkit", sizeof typeStr);
            case ZONE_TYPE_AMMO: strcopy(typeStr, "Municion", sizeof typeStr);
            case ZONE_TYPE_VEHICLE: strcopy(typeStr, "Vehiculos", sizeof typeStr);
            default:
                strcopy(typeStr, "{AAAAAA}(sin definir)", sizeof typeStr);
        }
        format(typeText, sizeof(typeText), "%s", typeStr);

        new captureTimeText[32];
        format(captureTimeText, sizeof(captureTimeText), "%d", TempZone[playerid][CaptureTime] / 1000);

        format(str, sizeof(str),
               "Nombre\t%s\nTipo\t%s\nMin X\t%.2f\nMin Y\t%.2f\nMax X\t%.2f\nMax Y\t%.2f\nTiempo de captura (seg)\t%s\nSiguiente",
               nameText,
               typeText,
               TempZone[playerid][MinX],
               TempZone[playerid][MinY],
               TempZone[playerid][MaxX],
               TempZone[playerid][MaxY],
               captureTimeText
              );

        if (!AwaitDialog(playerid, DIALOG_STYLE_TABLIST,
                "Crear Zona - Configura los datos",
                str,
                "Editar", "Cancelar",
                listitem, inputtext))
        {
            if (IsPlayerConnected(playerid))
                ResetZoneVariables(playerid);
            return 1;
        }
        if (!IsPlayerConnected(playerid))
            return 1;

        switch (listitem)
        {
            case 0:
            {
                if (AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Nombre de la Zona", "Escribi el nombre para esta zona:", "Aceptar", "Cancelar", listitem, inputtext))
                    format(TempZone[playerid][Name], 32, "%s", inputtext);
            }
            case 1:
            {
                if (AwaitDialog(playerid, DIALOG_STYLE_LIST, "Tipo de Zona", "Normal\nMedkit\nMunicion\nVehiculos", "Elegir", "Cancelar", listitem, inputtext))
                    TempZone[playerid][Type] = listitem;
            }
            case 2:
            {
                if (AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Min X", "Coordenada minima X:", "Aceptar", "Cancelar", listitem, inputtext))
                    TempZone[playerid][MinX] = floatstr(inputtext);
            }
            case 3:
            {
                if (AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Min Y", "Coordenada minima Y:", "Aceptar", "Cancelar", listitem, inputtext))
                    TempZone[playerid][MinY] = floatstr(inputtext);
            }
            case 4:
            {
                if (AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Max X", "Coordenada maxima X:", "Aceptar", "Cancelar", listitem, inputtext))
                    TempZone[playerid][MaxX] = floatstr(inputtext);
            }
            case 5:
            {
                if (AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Max Y", "Coordenada maxima Y:", "Aceptar", "Cancelar", listitem, inputtext))
                    TempZone[playerid][MaxY] = floatstr(inputtext);
            }
            case 6:
            {
                for (;;)
                {
                    if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Tiempo de Captura", "Ingresa el tiempo de captura en segundos (minimo 10):", "Aceptar", "Cancelar", listitem, inputtext))
                        break;

                    new seconds = strval(inputtext);
                    if (seconds < 10)
                    {
                        SendWZMessage(playerid, COLOR_CRIMSON, "El tiempo minimo de captura es 10 segundos.");
                        continue;
                    }

                    TempZone[playerid][CaptureTime] = seconds * 1000;
                    break;
                }
            }
            case 7:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_MSGBOX, "Confirmar creacion", "Estas seguro que queres crear esta zona?", "Crear", "Cancelar", listitem, inputtext))
                    continue;

                new zoneName[32];
                format(zoneName, sizeof zoneName, "%s", TempZone[playerid][Name]);
                new ZoneType:zoneType = TempZone[playerid][Type];
                new Float:minX = TempZone[playerid][MinX];
                new Float:minY = TempZone[playerid][MinY];
                new Float:maxX = TempZone[playerid][MaxX];
                new Float:maxY = TempZone[playerid][MaxY];
                new captureTime = TempZone[playerid][CaptureTime];
                new activeBoundaryID = GetActiveBoundaryID();

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "INSERT INTO zones (name, type, min_x, min_y, max_x, max_y, clan_id, boundary_id, capture_time) VALUES ('%e', %d, %f, %f, %f, %f, 0, %d, %d)",
                             zoneName,
                             zoneType,
                             minX,
                             minY,
                             maxX,
                             maxY,
                             activeBoundaryID,
                             captureTime
                            );
                await mysql_aquery(Connection, szQuery);

                new insertId = cache_insert_id();

                new freeSlot = -1;
                for (new i = 0; i < MAX_ZONES; i++)
                {
                    if (ZoneData[i][GZID] == INVALID_GANG_ZONE)
                    {
                        freeSlot = i;
                        break;
                    }
                }

                if (freeSlot == -1)
                {
                    if (IsPlayerConnected(playerid))
                    {
                        SendClientMessage(playerid, -1, "Error: No hay slots libres para mas zonas.");
                        ResetZoneVariables(playerid);
                    }
                    return 1;
                }

                ZoneData[freeSlot][ID] = insertId;
                format(ZoneData[freeSlot][Name], 32, "%s", zoneName);
                ZoneData[freeSlot][Type] = zoneType;
                ZoneData[freeSlot][MinX] = minX;
                ZoneData[freeSlot][MinY] = minY;
                ZoneData[freeSlot][MaxX] = maxX;
                ZoneData[freeSlot][MaxY] = maxY;
                ZoneData[freeSlot][ClanID] = 0;
                ZoneData[freeSlot][Color] = 0xCCCCCCAA;
                ZoneData[freeSlot][CaptureTime] = captureTime;

                ZoneData[freeSlot][GZID] = GangZoneCreate(
                                               ZoneData[freeSlot][MinX],
                                               ZoneData[freeSlot][MinY],
                                               ZoneData[freeSlot][MaxX],
                                               ZoneData[freeSlot][MaxY]
                                           );

                if (ZoneData[freeSlot][GZID] != INVALID_GANG_ZONE)
                {
                    for (new i = 0; i < MAX_PLAYERS; i++)
                    {
                        if (IsPlayerConnected(i))
                        {
                            totalZones++;

                            UseGangZoneCheck(ZoneData[freeSlot][GZID], true);

                            CreateZoneMapIcon(freeSlot);
                        }
                    }

                    if (IsPlayerConnected(playerid))
                        SendClientMessage(playerid, COLOR_GREEN, "Zona creada y mostrada a todos los jugadores.");
                    printf("[ZONES] new zone '%s' created - id: %d, gzid: %d",
                           ZoneData[freeSlot][Name], ZoneData[freeSlot][ID], ZoneData[freeSlot][GZID]);
                }
                else if (IsPlayerConnected(playerid))
                {
                    SendClientMessage(playerid, -1, "Error: No se pudo crear la gang zone.");
                }

                if (IsPlayerConnected(playerid))
                    ResetZoneVariables(playerid);
                return 1;
            }
        }
    }
}

CMD:zonas(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3) return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes permiso para usar este comando.");
    ShowZonesDialog(playerid);
    return 1;
}

stock ShowZonesDialog(playerid)
{
    yield 1;
    new list[1024];
    list[0] = EOS;

    for (new i = 0; i < MAX_ZONES; i++)
    {
        if (ZoneData[i][GZID] != INVALID_GANG_ZONE)
        {
            format(list, sizeof(list),
                   "%s%s (ID: %d)\n",
                   list,
                   ZoneData[i][Name],
                   i
                  );
        }
    }

    if (!strlen(list))
        return SendClientMessage(playerid, -1, "No hay zonas disponibles.");

    new listitem, inputtext[128];
    if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, "Zonas", list, "Escoger", "Cerrar", listitem, inputtext))
        return 1;
    if (!IsPlayerConnected(playerid))
        return 1;

    selectedZone[playerid] = listitem;

    if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, "Opciones", "Teletransportar\nEditar\n{FF0000}Eliminar", "Escoger", "Cerrar", listitem, inputtext))
        return 1;
    if (!IsPlayerConnected(playerid))
        return 1;

    if (listitem == 0)
    {
        new Float:groundZ;
        CA_FindZ_For2DCoord(ZoneData[selectedZone[playerid]][MinX], ZoneData[selectedZone[playerid]][MinY], groundZ);
        new Float:centerX = (ZoneData[selectedZone[playerid]][MinX] + ZoneData[selectedZone[playerid]][MaxX]) / 2.0;
        new Float:centerY = (ZoneData[selectedZone[playerid]][MinY] + ZoneData[selectedZone[playerid]][MaxY]) / 2.0;
        SetPlayerPos(playerid, centerX, centerY, groundZ + 1.0);
    }
    else if (listitem == 1)
    {
        ShowEditZoneDialog(playerid);
    }
    else if (listitem == 2)
    {
        mysql_format(Connection, szQuery, sizeof(szQuery),
                     "DELETE FROM zones WHERE id = %d",
                     ZoneData[selectedZone[playerid]][ID]
                    );
        mysql_tquery(Connection, szQuery);

        if (ZoneData[selectedZone[playerid]][MapIconID] != -1)
        {
            foreach (new pid : Player)
            {
                if (IsPlayerConnected(pid))
                {
                    RemovePlayerMapIcon(pid, ZoneData[selectedZone[playerid]][MapIconID]);
                }
            }
            ZoneData[selectedZone[playerid]][MapIconID] = -1;
        }

        GangZoneHideForAll(ZoneData[selectedZone[playerid]][GZID]);
        GangZoneDestroy(ZoneData[selectedZone[playerid]][GZID]);

        format(szString, sizeof(szString), "Zona %s eliminada.", ZoneData[selectedZone[playerid]][Name]);
        SendClientMessage(playerid, COLOR_CRIMSON, szString);

        ZoneData[selectedZone[playerid]][GZID] = INVALID_GANG_ZONE;
        selectedZone[playerid] = -1;
    }
    return 1;
}

stock ShowEditZoneDialog(playerid)
{
    yield 1;
    new listitem, inputtext[128];

    for (;;)
    {
        new zoneid = selectedZone[playerid];
        new str[512];

        new typeStr[32];
        switch (ZoneData[zoneid][Type])
        {
            case ZONE_TYPE_NORMAL: strcopy(typeStr, "Normal", sizeof typeStr);
            case ZONE_TYPE_MEDKIT: strcopy(typeStr, "Medkit", sizeof typeStr);
            case ZONE_TYPE_AMMO: strcopy(typeStr, "Municion", sizeof typeStr);
            case ZONE_TYPE_VEHICLE: strcopy(typeStr, "Vehiculos", sizeof typeStr);
            default: strcopy(typeStr, "Normal", sizeof typeStr);
        }

        format(str, sizeof(str),
               "Nombre\t%s\nTipo\t%s\nMin X\t%.2f\nMin Y\t%.2f\nMax X\t%.2f\nMax Y\t%.2f\nTiempo de captura (seg)\t%d",
               ZoneData[zoneid][Name],
               typeStr,
               ZoneData[zoneid][MinX],
               ZoneData[zoneid][MinY],
               ZoneData[zoneid][MaxX],
               ZoneData[zoneid][MaxY],
               ZoneData[zoneid][CaptureTime] / 1000
              );

        if (!AwaitDialog(playerid, DIALOG_STYLE_TABLIST,
                "Editar Zona",
                str,
                "Editar", "Cancelar",
                listitem, inputtext))
            return 1;
        if (!IsPlayerConnected(playerid))
            return 1;

        zoneid = selectedZone[playerid];

        switch (listitem)
        {
            case 0:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Nombre de la Zona", "Escribi el nuevo nombre para esta zona:", "Aceptar", "Cancelar", listitem, inputtext))
                    continue;

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "UPDATE zones SET name = '%e' WHERE id = %d",
                             inputtext,
                             ZoneData[zoneid][ID]);
                mysql_tquery(Connection, szQuery);

                format(ZoneData[zoneid][Name], 32, "%s", inputtext);
                SendClientMessage(playerid, COLOR_GREEN, "Nombre de la zona actualizado.");
            }
            case 1:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, "Tipo de Zona", "Normal\nMedkit\nMunicion\nVehiculos", "Elegir", "Cancelar", listitem, inputtext))
                    continue;

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "UPDATE zones SET type = %d WHERE id = %d",
                             listitem,
                             ZoneData[zoneid][ID]);
                mysql_tquery(Connection, szQuery);

                ZoneData[zoneid][Type] = listitem;

                if (ZoneData[zoneid][MapIconID] != -1)
                {
                    foreach (new pid : Player)
                    {
                        if (IsPlayerConnected(pid))
                        {
                            RemovePlayerMapIcon(pid, ZoneData[zoneid][MapIconID]);
                        }
                    }
                    ZoneData[zoneid][MapIconID] = -1;
                }
                CreateZoneMapIcon(zoneid);

                SendClientMessage(playerid, COLOR_GREEN, "Tipo de la zona actualizado.");
            }
            case 2:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Min X", "Coordenada minima X:", "Aceptar", "Cancelar", listitem, inputtext))
                    continue;

                new Float:value = floatstr(inputtext);

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "UPDATE zones SET min_x = %f WHERE id = %d",
                             value,
                             ZoneData[zoneid][ID]);
                mysql_tquery(Connection, szQuery);

                ZoneData[zoneid][MinX] = value;

                GangZoneDestroy(ZoneData[zoneid][GZID]);
                ZoneData[zoneid][GZID] = GangZoneCreate(ZoneData[zoneid][MinX], ZoneData[zoneid][MinY], ZoneData[zoneid][MaxX], ZoneData[zoneid][MaxY]);
                UseGangZoneCheck(ZoneData[zoneid][GZID], true);

                if (ZoneData[zoneid][MapIconID] != -1)
                {
                    foreach (new pid : Player)
                    {
                        if (IsPlayerConnected(pid))
                        {
                            RemovePlayerMapIcon(pid, ZoneData[zoneid][MapIconID]);
                        }
                    }
                    ZoneData[zoneid][MapIconID] = -1;
                }
                CreateZoneMapIcon(zoneid);

                SendClientMessage(playerid, COLOR_GREEN, "Coordenada Min X actualizada.");
            }
            case 3:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Min Y", "Coordenada minima Y:", "Aceptar", "Cancelar", listitem, inputtext))
                    continue;

                new Float:value = floatstr(inputtext);

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "UPDATE zones SET min_y = %f WHERE id = %d",
                             value,
                             ZoneData[zoneid][ID]);
                mysql_tquery(Connection, szQuery);

                ZoneData[zoneid][MinY] = value;

                GangZoneDestroy(ZoneData[zoneid][GZID]);
                ZoneData[zoneid][GZID] = GangZoneCreate(ZoneData[zoneid][MinX], ZoneData[zoneid][MinY], ZoneData[zoneid][MaxX], ZoneData[zoneid][MaxY]);
                UseGangZoneCheck(ZoneData[zoneid][GZID], true);

                if (ZoneData[zoneid][MapIconID] != -1)
                {
                    foreach (new pid : Player)
                    {
                        if (IsPlayerConnected(pid))
                        {
                            RemovePlayerMapIcon(pid, ZoneData[zoneid][MapIconID]);
                        }
                    }
                    ZoneData[zoneid][MapIconID] = -1;
                }
                CreateZoneMapIcon(zoneid);

                SendClientMessage(playerid, COLOR_GREEN, "Coordenada Min Y actualizada.");
            }
            case 4:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Max X", "Coordenada maxima X:", "Aceptar", "Cancelar", listitem, inputtext))
                    continue;

                new Float:value = floatstr(inputtext);

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "UPDATE zones SET max_x = %f WHERE id = %d",
                             value,
                             ZoneData[zoneid][ID]);
                mysql_tquery(Connection, szQuery);

                ZoneData[zoneid][MaxX] = value;

                GangZoneDestroy(ZoneData[zoneid][GZID]);
                ZoneData[zoneid][GZID] = GangZoneCreate(ZoneData[zoneid][MinX], ZoneData[zoneid][MinY], ZoneData[zoneid][MaxX], ZoneData[zoneid][MaxY]);
                UseGangZoneCheck(ZoneData[zoneid][GZID], true);

                if (ZoneData[zoneid][MapIconID] != -1)
                {
                    foreach (new pid : Player)
                    {
                        if (IsPlayerConnected(pid))
                        {
                            RemovePlayerMapIcon(pid, ZoneData[zoneid][MapIconID]);
                        }
                    }
                    ZoneData[zoneid][MapIconID] = -1;
                }
                CreateZoneMapIcon(zoneid);

                SendClientMessage(playerid, COLOR_GREEN, "Coordenada Max X actualizada.");
            }
            case 5:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Max Y", "Coordenada maxima Y:", "Aceptar", "Cancelar", listitem, inputtext))
                    continue;

                new Float:value = floatstr(inputtext);

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "UPDATE zones SET max_y = %f WHERE id = %d",
                             value,
                             ZoneData[zoneid][ID]);
                mysql_tquery(Connection, szQuery);

                ZoneData[zoneid][MaxY] = value;

                GangZoneDestroy(ZoneData[zoneid][GZID]);
                ZoneData[zoneid][GZID] = GangZoneCreate(ZoneData[zoneid][MinX], ZoneData[zoneid][MinY], ZoneData[zoneid][MaxX], ZoneData[zoneid][MaxY]);
                UseGangZoneCheck(ZoneData[zoneid][GZID], true);

                if (ZoneData[zoneid][MapIconID] != -1)
                {
                    foreach (new pid : Player)
                    {
                        if (IsPlayerConnected(pid))
                        {
                            RemovePlayerMapIcon(pid, ZoneData[zoneid][MapIconID]);
                        }
                    }
                    ZoneData[zoneid][MapIconID] = -1;
                }
                CreateZoneMapIcon(zoneid);

                SendClientMessage(playerid, COLOR_GREEN, "Coordenada Max Y actualizada.");
            }
            case 6:
            {
                for (;;)
                {
                    if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Tiempo de Captura", "Ingresa el tiempo de captura en segundos (minimo 10):", "Aceptar", "Cancelar", listitem, inputtext))
                        break;

                    new seconds = strval(inputtext);
                    if (seconds < 10)
                    {
                        SendWZMessage(playerid, COLOR_CRIMSON, "El tiempo minimo de captura es 10 segundos.");
                        continue;
                    }

                    new captureTimeMs = seconds * 1000;

                    mysql_format(Connection, szQuery, sizeof(szQuery),
                                 "UPDATE zones SET capture_time = %d WHERE id = %d",
                                 captureTimeMs,
                                 ZoneData[zoneid][ID]);
                    mysql_tquery(Connection, szQuery);

                    ZoneData[zoneid][CaptureTime] = captureTimeMs;
                    SendClientMessage(playerid, COLOR_GREEN, "Tiempo de captura actualizado.");
                    break;
                }
            }
        }
    }
}
