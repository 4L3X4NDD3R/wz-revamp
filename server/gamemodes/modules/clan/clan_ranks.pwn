enum E_RANK_DATA
{
    ID,
    Level,
    Name[32],
    Acronym[10]
}

enum RankTempData
{
    RankName[32],
    RankAcronym[10],
    RankLevel
}

new TempRank[MAX_PLAYERS][RankTempData];
new ClanRanks[MAX_PLAYERS][MAX_CLAN_RANKS][E_RANK_DATA];
new ClanRankCount[MAX_PLAYERS];

new SelectedRankIndex[MAX_PLAYERS];


CMD:crearrango(playerid, params[])
{
    if (PlayerClan[playerid][ClanID] <= 0 || PlayerClan[playerid][ClanLeader] != 1)
        return SendClientMessage(playerid, -1, "{FF0000}No tienes permiso para crear rangos.");

    TempRank[playerid][RankLevel] = 1;

    new listitem;
    new inputtext[128];

    if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Nombre del Rango", "Ejemplo: Sargento", "Siguiente", "Cancelar", listitem, inputtext))
        return 1;
    if (!IsPlayerConnected(playerid))
        return 1;
    format(TempRank[playerid][RankName], 32, "%s", inputtext);

    if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Acronimo", "Ejemplo: Sgt", "Siguiente", "Cancelar", listitem, inputtext))
        return 1;
    if (!IsPlayerConnected(playerid))
        return 1;
    format(TempRank[playerid][RankAcronym], 10, "%s", inputtext);

    for (;;)
    {
        if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Nivel del Rango", "Nivel jerarquico (1 para mas bajo, mayor numero = mayor jerarquia)", "Crear", "Cancelar", listitem, inputtext))
            return 1;
        if (!IsPlayerConnected(playerid))
            return 1;

        TempRank[playerid][RankLevel] = strval(inputtext);
        mysql_format(Connection, szQuery, sizeof(szQuery), "SELECT * FROM clan_ranks WHERE clan_id=%d AND level=%d", PlayerClan[playerid][ClanID], TempRank[playerid][RankLevel]);
        printf("[RANK QUERY]: %s", szQuery);
        SendClientMessage(playerid, -1, "Comprobando...");

        yield 1;
        await mysql_aquery(Connection, szQuery);
        if (!IsPlayerConnected(playerid))
            return 1;

        SendClientMessage(playerid, -1, "Comprobando 2...");
        if (cache_num_rows())
        {
            SendClientMessage(playerid, -1, "{FF0000}Ya existe un rango con ese nivel jerarquico en tu clan.");
            SendClientMessage(playerid, -1, "Comprobada existencia...");
            continue;
        }

        SendClientMessage(playerid, -1, "dale pasa pas ano pas anada...");
        new name[32], acr[10];
        format(name, sizeof(name), "%s", TempRank[playerid][RankName]);
        format(acr, sizeof(acr), "%s", TempRank[playerid][RankAcronym]);

        mysql_format(Connection, szQuery, sizeof(szQuery),
                     "INSERT INTO clan_ranks (clan_id, name, acronym, level) VALUES (%d, '%s', '%s', %d)",
                     PlayerClan[playerid][ClanID], name, acr, TempRank[playerid][RankLevel]);

        mysql_tquery(Connection, szQuery);
        SendClientMessage(playerid, -1, "{00FF00}Rango creado correctamente!");
        return 1;
    }
}

CMD:rangos(playerid, params[])
{
    if (PlayerClan[playerid][ClanID] <= 0 || PlayerClan[playerid][ClanLeader] != 1)
        return SendClientMessage(playerid, -1, "{FF0000}No tienes permiso.");

    mysql_format(Connection, szQuery, sizeof szQuery,
                 "SELECT id,name,acronym,level FROM clan_ranks WHERE clan_id=%d ORDER BY level ASC",
                 PlayerClan[playerid][ClanID]);

    yield 1;
    await mysql_aquery(Connection, szQuery);
    if (!IsPlayerConnected(playerid))
        return 1;

    new rows = cache_num_rows();
    if (!rows) return SendClientMessage(playerid, -1, "No hay rangos.");

    ClanRankCount[playerid] = rows;

    new list[512];
    list[0] = EOS;

    for (new i; i < rows; i++)
    {
        cache_get_value_name_int(i, "id",    ClanRanks[playerid][i][ID]);
        cache_get_value_name_int(i, "level", ClanRanks[playerid][i][Level]);
        cache_get_value_name(i, "name",      ClanRanks[playerid][i][Name]);
        cache_get_value_name(i, "acronym",   ClanRanks[playerid][i][Acronym]);

        format(list, sizeof list, "%s%s (%d)\n",
               list,
               ClanRanks[playerid][i][Name],
               ClanRanks[playerid][i][Level]);
    }

    new listitem;
    new inputtext[128];

    for (;;)
    {
        if (!AwaitDialog(playerid, DIALOG_STYLE_LIST,
                "Rangos", list, "Seleccionar", "Cerrar",
                listitem, inputtext))
            return 1;
        if (!IsPlayerConnected(playerid))
            return 1;

        SelectedRankIndex[playerid] = listitem;

        if (!AwaitDialog(playerid, DIALOG_STYLE_LIST,
                "Opciones",
                "Editar nombre\nEditar acronimo\nEditar nivel\nEliminar",
                "Aceptar", "Cancelar",
                listitem, inputtext))
            continue;
        if (!IsPlayerConnected(playerid))
            return 1;

        new idx = SelectedRankIndex[playerid];

        switch (listitem)
        {
            case 0:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT,
                        "Editar nombre", "Nuevo nombre", "Aceptar", "Cancelar",
                        listitem, inputtext))
                    continue;
                if (!IsPlayerConnected(playerid))
                    return 1;

                mysql_format(Connection, szQuery, sizeof szQuery,
                             "UPDATE clan_ranks SET name='%s' WHERE id=%d",
                             inputtext,
                             ClanRanks[playerid][idx][ID]);

                mysql_tquery(Connection, szQuery);
                ReloadClanRanks(PlayerClan[playerid][ClanID]);
                if (!IsPlayerConnected(playerid))
                    return 1;
                SendClientMessage(playerid, -1, "Nombre actualizado.");
                return 1;
            }
            case 1:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT,
                        "Editar acronimo", "Nuevo acronimo", "Aceptar", "Cancelar",
                        listitem, inputtext))
                    continue;
                if (!IsPlayerConnected(playerid))
                    return 1;

                mysql_format(Connection, szQuery, sizeof szQuery,
                             "UPDATE clan_ranks SET acronym='%s' WHERE id=%d",
                             inputtext,
                             ClanRanks[playerid][idx][ID]);

                mysql_tquery(Connection, szQuery);
                ReloadClanRanks(PlayerClan[playerid][ClanID]);
                if (!IsPlayerConnected(playerid))
                    return 1;
                SendClientMessage(playerid, -1, "Acronimo actualizado.");
                return 1;
            }
            case 2:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT,
                        "Editar nivel", "Nuevo nivel", "Aceptar", "Cancelar",
                        listitem, inputtext))
                    continue;
                if (!IsPlayerConnected(playerid))
                    return 1;

                TempRank[playerid][RankLevel] = strval(inputtext);

                new rankId = ClanRanks[playerid][idx][ID];

                mysql_format(
                    Connection,
                    szQuery,
                    sizeof szQuery,
                    "SELECT id FROM clan_ranks \
                     WHERE clan_id = %d AND level = %d AND id != %d LIMIT 1",
                    PlayerClan[playerid][ClanID],
                    TempRank[playerid][RankLevel],
                    rankId
                );

                yield 1;
                await mysql_aquery(Connection, szQuery);
                if (!IsPlayerConnected(playerid))
                    return 1;

                if (cache_num_rows())
                {
                    SendClientMessage(playerid, -1,
                                      "{FF0000}Ya existe otro rango con ese nivel en tu clan.");
                    continue;
                }

                mysql_format(
                    Connection,
                    szQuery,
                    sizeof szQuery,
                    "UPDATE clan_ranks SET level = %d WHERE id = %d",
                    TempRank[playerid][RankLevel],
                    rankId
                );

                mysql_tquery(Connection, szQuery);
                ReloadClanRanks(PlayerClan[playerid][ClanID]);
                if (!IsPlayerConnected(playerid))
                    return 1;
                SendClientMessage(playerid, -1, "Nivel actualizado.");
                return 1;
            }
            case 3:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_MSGBOX,
                        "Eliminar rango", "Seguro que deseas eliminarlo?", "Si", "No",
                        listitem, inputtext))
                    continue;
                if (!IsPlayerConnected(playerid))
                    return 1;

                mysql_format(Connection, szQuery, sizeof szQuery,
                             "DELETE FROM clan_ranks WHERE id=%d",
                             ClanRanks[playerid][idx][ID]);

                mysql_tquery(Connection, szQuery);
                ReloadClanRanks(PlayerClan[playerid][ClanID]);
                if (!IsPlayerConnected(playerid))
                    return 1;
                SendClientMessage(playerid, -1, "Rango eliminado.");
                return 1;
            }
        }
    }
}

stock ReloadClanRanks(clanid)
{
    mysql_format(Connection, szQuery, sizeof szQuery,
                 "SELECT id, name, acronym, level FROM clan_ranks WHERE clan_id = %d",
                 clanid
                );
    yield 1;
    await mysql_aquery(Connection, szQuery);
    ApplyReloadedClanRanks(clanid);
}

stock ApplyReloadedClanRanks(clanid)
{
    for (new i = 0; i < MAX_CLAN_RANKS; i++)
    {
        ClanRanks[clanid][i][ID] = 0;
        ClanRanks[clanid][i][Level] = 0;
        ClanRanks[clanid][i][Name][0] = EOS;
        ClanRanks[clanid][i][Acronym][0] = EOS;
    }

    new rows = cache_num_rows();
    for (new i = 0; i < rows; i++)
    {
        cache_get_value_name_int(i, "id", ClanRanks[clanid][i][ID]);
        cache_get_value_name_int(i, "level", ClanRanks[clanid][i][Level]);
        cache_get_value_name(i, "name", ClanRanks[clanid][i][Name]);
        cache_get_value_name(i, "acronym", ClanRanks[clanid][i][Acronym]);
    }

    UpdateOnlinePlayersRanks(clanid);
    return 1;
}

stock UpdateOnlinePlayersRanks(clanid)
{
    foreach (new i : Player)
    {
        if (PlayerClan[i][ClanID] != clanid)
            continue;

        new rankId = PlayerClan[i][ClanRank];

        for (new r = 0; r < MAX_CLAN_RANKS; r++)
        {
            if (ClanRanks[clanid][r][ID] == rankId)
            {
                PlayerRank[i][ID] = rankId;
                PlayerRank[i][Level] = ClanRanks[clanid][r][Level];

                strcopy(PlayerRank[i][Name], ClanRanks[clanid][r][Name]);
                strcopy(PlayerRank[i][Acronym], ClanRanks[clanid][r][Acronym]);

                RefreshNametagFor(i);
                break;
            }
        }

        ClanSkins_LoadForPlayer(i);
    }
}
