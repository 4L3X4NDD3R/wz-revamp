CMD:cambiarclan(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3)
    {
        SendWZMessage(playerid, COLOR_CRIMSON,
                      "Solo los administradores pueden usar este comando.");
        return 1;
    }

    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "SELECT `id`,`name` FROM `clans` ORDER BY `name` ASC"
                );
    yield 1;
    await mysql_aquery(Connection, szQuery);
    if (!IsPlayerConnected(playerid))
        return 1;

    new rows = cache_num_rows();
    if (rows <= 0)
    {
        SendClientMessage(playerid, -1, "No hay clanes registrados en la base de datos.");
        return 1;
    }

    if (rows > MAX_CLANS) rows = MAX_CLANS;
    ClanCount[playerid] = rows;

    new list[1024] = "";
    new tmpName[528];
    new id;

    for (new i = 0; i < rows; i++)
    {
        cache_get_value_name_int(i, "id", id);
        cache_get_value_name(i, "name", tmpName, sizeof(tmpName));

        Clans[playerid][i] = id;

        format(ClanNames[playerid][i], 528, "%s (ID: %d)", tmpName, id);

        format(list, sizeof(list), "%s%s\n", list, ClanNames[playerid][i]);
    }

    new listitem;
    new inputtext[128];
    if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, "Seleccionar Clan", list, "Seleccionar", "Cancelar", listitem, inputtext))
        return 1;
    if (!IsPlayerConnected(playerid))
        return 1;

    new gcount = ClanCount[playerid];
    if (listitem < 0 || listitem >= gcount)
    {
        SendWZMessage(playerid, COLOR_CRIMSON, "Seleccion invalida.");
        return 1;
    }

    new chosenClanID = Clans[playerid][listitem];

    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "SELECT `id`,`name`,`tag`,`color`,`skin`,`spawn_x`,`spawn_y`,`spawn_z`,`spawn_angle` \
         FROM `clans` \
         WHERE `id` = %d",
                 chosenClanID
                );
    printf("[DEBUG] QUERY SELECCIONAR CLAN: %s", szQuery);
    yield 1;
    await mysql_aquery(Connection, szQuery);
    if (!IsPlayerConnected(playerid))
        return 1;

    rows = cache_num_rows();
    if (rows != 1)
    {
        SendWZMessage(playerid, COLOR_CRIMSON, "Ocurrio un error al cambiar el clan.");
        return 1;
    }

    // TODO: repetitive with OnLoadPlayerClanData, simplify later
    new color[12];
    cache_get_value_name_int(0, "id", PlayerClan[playerid][ClanID]);
    cache_get_value_name_float(0, "spawn_x", PlayerClan[playerid][ClanSpawnX]);
    cache_get_value_name_float(0, "spawn_y", PlayerClan[playerid][ClanSpawnY]);
    cache_get_value_name_float(0, "spawn_z", PlayerClan[playerid][ClanSpawnZ]);
    cache_get_value_name_float(0, "spawn_angle", PlayerClan[playerid][ClanSpawnA]);
    cache_get_value_name_int(0, "skin", PlayerClan[playerid][ClanSkin]);
    cache_get_value_name(0, "tag", PlayerClan[playerid][ClanTag]);
    cache_get_value_name(0, "name", PlayerClan[playerid][ClanName]);
    cache_get_value_name(0, "color", color);

    PlayerClan[playerid][ClanColor] = HexToInt(color);

    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "UPDATE `users` \
            SET `clan_id`     = %d, \
                `clan_leader` = 1, \
                `clan_rank`   = 1 \
          WHERE `id` = %d",
                 PlayerClan[playerid][ClanID], Player[playerid][ID]
                );
    mysql_tquery(Connection, szQuery);

    CallLocalFunction("UpdateNameTag", "i", playerid);
    PlayerClan[playerid][ClanLeader] = 1;
    PlayerClan[playerid][ClanRank] = 1;
    GetAccountName(playerid, szName, sizeof(szName));
    format(PlayerClan[playerid][ClanNickname], MAX_PLAYER_NAME, "%s", szName);

    PlayerRank[playerid][ID]        = 0;
    PlayerRank[playerid][ClanID]   = PlayerClan[playerid][ClanID];
    PlayerRank[playerid][Name]     = 0;
    PlayerRank[playerid][Level]     = 0;
    PlayerRank[playerid][Acronym]     = 0;

    RefreshNametagFor(playerid);

    format(szString, sizeof(szString), "Tu clan ha sido cambiado a %s y ahora sos lider.", PlayerClan[playerid][ClanName]);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    ClanSkins_ApplyClanDefault(playerid);
    ClanSkins_LoadForPlayer(playerid);

    LoadClanSpawnForBoundaryOnClanChange(playerid, PlayerClan[playerid][ClanID], Player[playerid][Skin]);
    return 1;
}

// load clan spawn for the active boundary when changing clan
stock LoadClanSpawnForBoundaryOnClanChange(playerid, clan_id, skin)
{
    new activeBoundaryID = GetActiveBoundaryID();
    
    printf("[CLAN SWITCH DEBUG] Player %d changing to clan %d - Checking spawn for boundary ID: %d",
        playerid, clan_id, activeBoundaryID);
    printf("[CLAN SWITCH DEBUG] Fallback spawn coordinates (from clans table): (%.2f, %.2f, %.2f, %.2f)",
        PlayerClan[playerid][ClanSpawnX], PlayerClan[playerid][ClanSpawnY],
        PlayerClan[playerid][ClanSpawnZ], PlayerClan[playerid][ClanSpawnA]);
    
    mysql_format(Connection, szQuery, sizeof(szQuery),
        "SELECT x, y, z, angle FROM clan_spawns WHERE clan_id = %d AND boundary_id = %d LIMIT 1",
        clan_id, activeBoundaryID);
    
    printf("[CLAN SWITCH DEBUG] Query: %s", szQuery);
    
    yield 1;
    await mysql_aquery(Connection, szQuery);
    if (!IsPlayerConnected(playerid))
        return 1;

    new Float:x, Float:y, Float:z, Float:angle;
    activeBoundaryID = GetActiveBoundaryID();
    new spawnRows = cache_num_rows();
    
    if (spawnRows > 0)
    {
        cache_get_value_name_float(0, "x", x);
        cache_get_value_name_float(0, "y", y);
        cache_get_value_name_float(0, "z", z);
        cache_get_value_name_float(0, "angle", angle);
        
        PlayerClan[playerid][ClanSpawnX] = x;
        PlayerClan[playerid][ClanSpawnY] = y;
        PlayerClan[playerid][ClanSpawnZ] = z;
        PlayerClan[playerid][ClanSpawnA] = angle;
        
        printf("[CLAN SWITCH] ===== USING CLAN_SPAWNS (BOUNDARY-SPECIFIC) =====");
        printf("[CLAN SWITCH] Player: %d | Clan: %d | Boundary ID: %d", playerid, clan_id, activeBoundaryID);
        printf("[CLAN SWITCH] Spawn coordinates: (%.2f, %.2f, %.2f, %.2f)", x, y, z, angle);
        printf("[CLAN SWITCH] Source: clan_spawns table (boundary-specific spawn)");
    }
    else
    {
        x = PlayerClan[playerid][ClanSpawnX];
        y = PlayerClan[playerid][ClanSpawnY];
        z = PlayerClan[playerid][ClanSpawnZ];
        angle = PlayerClan[playerid][ClanSpawnA];
        
        printf("[CLAN SWITCH] ===== USING FALLBACK (CLANS TABLE) =====");
        printf("[CLAN SWITCH] Player: %d | Clan: %d | Boundary ID: %d", playerid, clan_id, activeBoundaryID);
        printf("[CLAN SWITCH] Spawn coordinates: (%.2f, %.2f, %.2f, %.2f)", x, y, z, angle);
        printf("[CLAN SWITCH] Source: clans table (fallback spawn)");
        printf("[CLAN SWITCH] Reason: No spawn found in clan_spawns for boundary %d", activeBoundaryID);
    }
    
    SetSpawnInfo(playerid, 0, skin, x, y, z, angle);
    UpdatePlayerMarkers(playerid);
    SpawnPlayer(playerid);
    
    return 1;
}
