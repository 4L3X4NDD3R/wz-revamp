enum SubdivisionTempData {
    SubName[32],
    SubAcronym[10],
    SubType[10] // "air" or "armoured"
};

enum SubdivisionData
{
    ID,
    Name[32],
    Acronym[10],
    Type[10]
};

new Subdivisions[MAX_PLAYERS][MAX_CLAN_SUBDIVISIONS][SubdivisionData];
new SubdivisionCount[MAX_PLAYERS];
new SelectedSubdivisionIndex[MAX_PLAYERS];
new TempSubdivision[MAX_PLAYERS][SubdivisionTempData];

CMD:crearrama(playerid, params[])
{
    if (PlayerClan[playerid][ClanID] <= 0 || PlayerClan[playerid][ClanLeader] != 1)
        return SendClientMessage(playerid, -1, "{FF0000}No tienes permiso para crear rangos.");

    ShowSubdivisionCreateDialog(playerid);
    return 1;
}

stock ShowSubdivisionCreateDialog(playerid)
{
    new str[256];
    new listitem;
    new inputtext[128];
    new bool:ok;
    new nameStr[64], acrStr[32], typeStr[32];
    new subName[32], subAcronym[10], subType[10];

    for (;;)
    {
        strunpack(subName, TempSubdivision[playerid][SubName]);
        strunpack(subAcronym, TempSubdivision[playerid][SubAcronym]);
        strunpack(subType, TempSubdivision[playerid][SubType]);

        format(nameStr, sizeof(nameStr), "%s", strlen(subName) ? subName : "{AAAAAA}(sin definir)");
        format(acrStr, sizeof(acrStr), "%s", strlen(subAcronym) ? subAcronym : "{AAAAAA}(sin definir)");

        if (!strlen(subType))
            format(typeStr, sizeof(typeStr), "{AAAAAA}(sin definir)");
        else if (strcmp(subType, "air", true) == 0)
            format(typeStr, sizeof(typeStr), "Aerea");
        else if (strcmp(subType, "armoured", true) == 0)
            format(typeStr, sizeof(typeStr), "Blindada");
        else
            format(typeStr, sizeof(typeStr), "{FF0000}(invalido)");

        format(str, sizeof(str),
               "Nombre\t%s\nAcronimo\t%s\nTipo\t%s\n\nCrear Subdivision\t{00FF00}Click para continuar",
               nameStr, acrStr, typeStr
              );

        if (!AwaitDialog(playerid, DIALOG_STYLE_TABLIST,
                "Crear Subdivision",
                str,
                "Seleccionar", "Cancelar",
                listitem, inputtext))
            return 1;
        if (!IsPlayerConnected(playerid))
            return 1;

        switch (listitem)
        {
            case 0:
            {
                ok = AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Nombre Subdivision", "Ingresa el nombre:", "Aceptar", "Cancelar", listitem, inputtext);
                if (!IsPlayerConnected(playerid))
                    return 1;
                if (ok)
                    format(TempSubdivision[playerid][SubName], 32, "%s", inputtext);
            }
            case 1:
            {
                ok = AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Acronimo", "Ejemplo: FA o FB", "Aceptar", "Cancelar", listitem, inputtext);
                if (!IsPlayerConnected(playerid))
                    return 1;
                if (ok)
                    format(TempSubdivision[playerid][SubAcronym], 10, "%s", inputtext);
            }
            case 2:
            {
                ok = AwaitDialog(playerid, DIALOG_STYLE_LIST, "Selecciona el tipo de subdivision", "Aerea (air)\nBlindada (armoured)", "Seleccionar", "Cancelar", listitem, inputtext);
                if (!IsPlayerConnected(playerid))
                    return 1;
                if (ok)
                {
                    switch (listitem)
                    {
                        case 0: TempSubdivision[playerid][SubType] = 1;
                        case 1: TempSubdivision[playerid][SubType] = 2;
                    }
                }
            }
            case 3:
            {
                if (!strlen(TempSubdivision[playerid][SubName]) || !strlen(TempSubdivision[playerid][SubAcronym]) || !strlen(TempSubdivision[playerid][SubType]))
                {
                    SendWZMessage(playerid, COLOR_CRIMSON, "Debes completar todos los campos.");
                    continue;
                }

                new name[32], acr[10];
                strunpack(name, TempSubdivision[playerid][SubName]);
                strunpack(acr, TempSubdivision[playerid][SubAcronym]);

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "INSERT INTO clan_subdivisions (clan_id, name, acronym, type) VALUES (%d, '%e', '%e', '%d')",
                             PlayerClan[playerid][ClanID], name, acr, TempSubdivision[playerid][SubType]);

                printf("[DEBUG] QUERY CREAR SUBDIVISION: %s", szQuery);

                mysql_tquery(Connection, szQuery);
                SendClientMessage(playerid, -1, "{00FF00}Subdivision creada correctamente!");
                return 1;
            }
        }
    }
}

CMD:ramas(playerid, params[])
{
    if (PlayerClan[playerid][ClanID] <= 0 || PlayerClan[playerid][ClanLeader] != 1)
        return SendClientMessage(playerid, -1, "{FF0000}No tienes permiso.");

    mysql_format(Connection, szQuery, sizeof szQuery,
                 "SELECT id,name,acronym,type FROM clan_subdivisions WHERE clan_id=%d ORDER BY type ASC",
                 PlayerClan[playerid][ClanID]);

    yield 1;
    await mysql_aquery(Connection, szQuery);
    if (!IsPlayerConnected(playerid))
        return 1;

    new rows = cache_num_rows();
    if (!rows) return SendClientMessage(playerid, -1, "No hay ramas.");

    SubdivisionCount[playerid] = rows;

    new list[512];
    list[0] = EOS;

    for (new i; i < rows; i++)
    {
        cache_get_value_name_int(i, "id",    Subdivisions[playerid][i][ID]);
        cache_get_value_name(i, "name",      Subdivisions[playerid][i][Name]);
        cache_get_value_name(i, "acronym",   Subdivisions[playerid][i][Acronym]);
        cache_get_value_name_int(i, "type",      Subdivisions[playerid][i][Type]);

        format(list, sizeof list, "%s%s (%s)\n",
               list,
               Subdivisions[playerid][i][Name],
               Subdivisions[playerid][i][Type]);
    }

    new listitem;
    new inputtext[128];

    for (;;)
    {
        if (!AwaitDialog(playerid, DIALOG_STYLE_LIST,
                "Subdivisiones", list, "Seleccionar", "Cerrar",
                listitem, inputtext))
            return 1;
        if (!IsPlayerConnected(playerid))
            return 1;

        SelectedSubdivisionIndex[playerid] = listitem;

        if (!AwaitDialog(playerid, DIALOG_STYLE_LIST,
                "Opciones",
                "Editar nombre\nEditar acronimo\nEditar tipo\nEliminar",
                "Aceptar", "Cancelar",
                listitem, inputtext))
            continue;
        if (!IsPlayerConnected(playerid))
            return 1;

        new idx = SelectedSubdivisionIndex[playerid];

        switch (listitem)
        {
            case 0:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Nombre Subdivision", "Ingresa el nombre:", "Aceptar", "Cancelar", listitem, inputtext))
                    continue;
                if (!IsPlayerConnected(playerid))
                    return 1;

                mysql_format(Connection, szQuery, sizeof szQuery,
                             "UPDATE clan_subdivisions SET name='%s' WHERE id=%d",
                             inputtext,
                             Subdivisions[playerid][idx][ID]);

                mysql_tquery(Connection, szQuery);
                ReloadClanSubdivisions(PlayerClan[playerid][ClanID]);
                if (!IsPlayerConnected(playerid))
                    return 1;
                SendClientMessage(playerid, -1, "Nombre actualizado.");
                return 1;
            }
            case 1:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Acronimo", "Ejemplo: FA o FB", "Aceptar", "Cancelar", listitem, inputtext))
                    continue;
                if (!IsPlayerConnected(playerid))
                    return 1;

                mysql_format(Connection, szQuery, sizeof szQuery,
                             "UPDATE clan_subdivisions SET acronym='%s' WHERE id=%d",
                             inputtext,
                             Subdivisions[playerid][idx][ID]);

                mysql_tquery(Connection, szQuery);
                ReloadClanSubdivisions(PlayerClan[playerid][ClanID]);
                if (!IsPlayerConnected(playerid))
                    return 1;
                SendClientMessage(playerid, -1, "Acronimo actualizado.");
                return 1;
            }
            case 2:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, "Selecciona el tipo de subdivision", "Aerea (air)\nBlindada (armoured)", "Seleccionar", "Cancelar", listitem, inputtext))
                    continue;
                if (!IsPlayerConnected(playerid))
                    return 1;

                // listitem 0 = air (1), listitem 1 = armoured (2)
                mysql_format(Connection, szQuery, sizeof szQuery,
                             "UPDATE clan_subdivisions SET type=%d WHERE id=%d",
                             listitem + 1,
                             Subdivisions[playerid][idx][ID]);

                mysql_tquery(Connection, szQuery);
                ReloadClanSubdivisions(PlayerClan[playerid][ClanID]);
                if (!IsPlayerConnected(playerid))
                    return 1;
                SendClientMessage(playerid, -1, "Tipo actualizado.");
                return 1;
            }
            case 3:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_MSGBOX, "Eliminar subdivision", "Estas seguro de eliminar esta subdivision?", "Eliminar", "Cancelar", listitem, inputtext))
                    continue;
                if (!IsPlayerConnected(playerid))
                    return 1;

                mysql_format(Connection, szQuery, sizeof szQuery,
                             "DELETE FROM clan_subdivisions WHERE id=%d",
                             Subdivisions[playerid][idx][ID]);

                mysql_tquery(Connection, szQuery);
                ReloadClanSubdivisions(PlayerClan[playerid][ClanID]);
                if (!IsPlayerConnected(playerid))
                    return 1;
                SendClientMessage(playerid, -1, "Subdivision eliminada.");
                return 1;
            }
        }
    }
}

stock ReloadClanSubdivisions(clanid)
{
    mysql_format(Connection, szQuery, sizeof szQuery,
                 "SELECT id, name, acronym, type FROM clan_subdivisions WHERE clan_id = %d",
                 clanid
                );
    yield 1;
    await mysql_aquery(Connection, szQuery);
    ApplyReloadedClanSubdivisions(clanid);
}

stock ApplyReloadedClanSubdivisions(clanid)
{
    for (new i = 0; i < MAX_CLAN_SUBDIVISIONS; i++)
    {
        Subdivisions[clanid][i][ID] = 0;
        Subdivisions[clanid][i][Type] = 0;
        Subdivisions[clanid][i][Name][0] = EOS;
        Subdivisions[clanid][i][Acronym][0] = EOS;
    }

    new rows = cache_num_rows();
    for (new i = 0; i < rows; i++)
    {
        cache_get_value_name_int(i, "id", Subdivisions[clanid][i][ID]);
        cache_get_value_name_int(i, "type", Subdivisions[clanid][i][Type]);
        cache_get_value_name(i, "name", Subdivisions[clanid][i][Name]);
        cache_get_value_name(i, "acronym", Subdivisions[clanid][i][Acronym]);
    }

    UpdateOnlinePlayersSubdivisions(clanid);
    return 1;
}

stock UpdateOnlinePlayersSubdivisions(clanid)
{
    foreach (new i : Player)
    {
        if (PlayerClan[i][ClanID] != clanid)
            continue;

        new subdivisionId = Player[i][SubdivisionID];

        for (new r = 0; r < MAX_CLAN_SUBDIVISIONS; r++)
        {
            if (Subdivisions[clanid][r][ID] == subdivisionId)
            {
                PlayerSubdivision[i][ID] = subdivisionId;
                PlayerSubdivision[i][Type] = Subdivisions[clanid][r][Type];

                strcopy(PlayerSubdivision[i][Name], Subdivisions[clanid][r][Name]);
                strcopy(PlayerSubdivision[i][Acronym], Subdivisions[clanid][r][Acronym]);

                RefreshNametagFor(i);
                break;
            }
        }

        ClanSkins_LoadForPlayer(i);
    }
}
