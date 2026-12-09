CMD:megustaomar(playerid, params[])
{
    if (!IsPlayerAdmin(playerid)) return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes permisos para usar este comando.");

    Player[playerid][AdminLevel] = 3;
    SendWZMessage(playerid, COLOR_GREEN, "Has usado un comando secreto... Me gusta Omar!");

    return 1;
}

CMD:banear(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 2)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    new targetid, reason[64];
    if (sscanf(params, "us[64]", targetid, reason))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Uso: /banear [ID jugador] [razon]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Jugador no conectado o inexistente.");
    if (targetid == playerid)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No puedes banearte a ti mismo.");
    if (Player[targetid][AdminLevel] >= Player[playerid][AdminLevel])
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No puedes banear a un admin de igual o mayor rango.");

    new pname[MAX_PLAYER_NAME], tname[MAX_PLAYER_NAME];
    GetPlayerName(playerid,  pname, sizeof(pname));
    GetPlayerName(targetid, tname, sizeof(tname));

    format(szString, sizeof(szString), "Has vetado a %s. Razon: %s", tname, reason);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof(szString), "%s ha sido vetado por %s. Razon: %s", tname, pname, reason);
    SendClientMessageToAll(COLOR_CRIMSON, szString);

    // mysql_format(Connection, query, sizeof(query),
    //     "INSERT INTO bans (admin_id, player_id, reason, date) VALUES (%d, %d, '%e', NOW())",
    //     Player[playerid][DBId], Player[targetid][DBId], reason);
    // mysql_tquery(Connection, query);

    BanEx(targetid, reason);
    return 1;
}

CMD:daradmin(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    new targetid, level;
    if (sscanf(params, "ui", targetid, level))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Uso: /daradmin [ID] [nivel 0-5]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Jugador no conectado o inexistente.");
    if (level < 0 || level > 5)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Nivel fuera de rango (0-5).");
    if (level > Player[playerid][AdminLevel])
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No puedes otorgar un nivel superior al tuyo.");
    if (targetid == playerid)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Modifica tu propio nivel con /setnivel si es necesario.");

    Player[targetid][AdminLevel] = level;
    CallingCards_TryUnlockAll(targetid);

    new pname[MAX_PLAYER_NAME], tname[MAX_PLAYER_NAME];
    GetPlayerName(playerid,  pname, sizeof(pname));
    GetPlayerName(targetid, tname, sizeof(tname));

    format(szString, sizeof szString,
           "Has establecido a %s como admin nivel %d.", tname, level);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof szString,
           "%s te ha establecido como admin nivel %d.", pname, level);
    SendWZMessage(targetid, COLOR_GREEN, szString);

    format(szString, sizeof szString,
           "%s ahora es admin nivel %d (otorgado por %s).",
           tname, level, pname);
    SendClientMessageToAll(COLOR_CRIMSON, szString);

    return 1;
}

CMD:cvida(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    new targetid, health;
    if (sscanf(params, "ui", targetid, health))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Uso: /cvida [ID jugador] [vida]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Jugador no conectado o inexistente.");

    if (health < 0 || health > 1000)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Vida fuera de rango (0-1000).");

    SetVehicleHealth(GetPlayerVehicleID(targetid), health);

    GetPlayerName(targetid, szName, sizeof(szName));
    GetPlayerName(playerid, szName2, sizeof(szName2));
    format(szString, sizeof szString, "Has establecido la vida del vehiculo de %s a %d.", szName, health);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof szString, "%s ha establecido la vida de tu vehiculo a %d.", szName2, health);
    SendWZMessage(targetid, COLOR_GREEN, szString);
    return 1;
}

CMD:conquistas(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    GetPlayerName(playerid, szName, sizeof(szName));
    
    // Toggle conquests
    ConquestsEnabled = !ConquestsEnabled;
    
    if (ConquestsEnabled)
    {
        SendWZMessage(playerid, COLOR_GREEN, "Las conquistas de zonas han sido habilitadas.");
        format(szString, sizeof szString, "%s ha habilitado las conquistas de zonas.", szName);
        SendClientMessageToAll(COLOR_GREEN, szString);
    }
    else
    {
        SendWZMessage(playerid, COLOR_CRIMSON, "Las conquistas de zonas han sido deshabilitadas.");
        format(szString, sizeof szString, "%s ha deshabilitado las conquistas de zonas.", szName);
        SendClientMessageToAll(COLOR_CRIMSON, szString);
    }
    
    return 1;
}

CMD:habilitarconquistas(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    GetPlayerName(playerid, szName, sizeof(szName));
    
    // Toggle conquests
    ConquestsEnabled = !ConquestsEnabled;
    
    if (ConquestsEnabled)
    {
        SendWZMessage(playerid, COLOR_GREEN, "Las conquistas de zonas han sido habilitadas.");
        format(szString, sizeof szString, "%s ha habilitado las conquistas de zonas.", szName);
        SendClientMessageToAll(COLOR_GREEN, szString);
    }
    else
    {
        SendWZMessage(playerid, COLOR_CRIMSON, "Las conquistas de zonas han sido deshabilitadas.");
        format(szString, sizeof szString, "%s ha deshabilitado las conquistas de zonas.", szName);
        SendClientMessageToAll(COLOR_CRIMSON, szString);
    }
    
    return 1;
}

CMD:darstart(playerid, params[]) {
    if (Player[playerid][AdminLevel] < 3)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    new score;
    score = GetPlayerScore(playerid);

    GivePlayerMoney(playerid, 5);
    CallingCards_OnMoneyChanged(playerid);
    SetPlayerScore(playerid, score + 5);
    CallingCards_TryUnlockAll(playerid);

    SendWZMessage(playerid, COLOR_GREEN, "Te has dado 5 de dinero y 5 de score");

    return 1;
}

CMD:ccadmin(playerid, params[])
{
    #pragma unused params

    if (Player[playerid][AdminLevel] < 3)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    if (!Player[playerid][Logged])
        return SendWZMessage(playerid, COLOR_CRIMSON, "Debes estar logueado.");

    CefCallingCard_OpenAdminMenu(playerid);
    return 1;
}

CMD:setscore(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    new targetid, score;
    if (sscanf(params, "ui", targetid, score))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Uso: /setscore [id] [score]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Jugador no conectado o inexistente.");

    if (!Player[targetid][Logged])
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Ese jugador no esta logueado.");

    if (score < 0 || score > 999999999)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Score fuera de rango (0-999999999).");

    SetPlayerScore(targetid, score);
    Player[targetid][Score] = score;
    CallingCards_TryUnlockAll(targetid);
    SyncPlayerEconomyTops(targetid);

    mysql_format(Connection, szQuery, sizeof szQuery,
                 "UPDATE `users` SET `score` = %d WHERE `id` = %d",
                 score, Player[targetid][ID]);
    mysql_tquery(Connection, szQuery);

    GetPlayerName(targetid, szName, sizeof szName);
    GetPlayerName(playerid, szName2, sizeof szName2);
    format(szString, sizeof szString, "Has establecido el score de %s a %d.", szName, score);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof szString, "%s ha establecido tu score a %d.", szName2, score);
    SendWZMessage(targetid, COLOR_GREEN, szString);
    return 1;
}

CMD:setmoney(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    new targetid, money;
    if (sscanf(params, "ui", targetid, money))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Uso: /setmoney [id] [dinero]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Jugador no conectado o inexistente.");

    if (!Player[targetid][Logged])
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Ese jugador no esta logueado.");

    if (money < 0 || money > 999999999)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Dinero fuera de rango (0-999999999).");

    ResetPlayerMoney(targetid);
    GivePlayerMoney(targetid, money);
    CallingCards_OnMoneyChanged(targetid);
    CallingCards_TryUnlockAll(targetid);
    SyncPlayerEconomyTops(targetid);

    mysql_format(Connection, szQuery, sizeof szQuery,
                 "UPDATE `users` SET `money` = %d WHERE `id` = %d",
                 money, Player[targetid][ID]);
    mysql_tquery(Connection, szQuery);

    GetPlayerName(targetid, szName, sizeof szName);
    GetPlayerName(playerid, szName2, sizeof szName2);
    format(szString, sizeof szString, "Has establecido el dinero de %s a $%d.", szName, money);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof szString, "%s ha establecido tu dinero a $%d.", szName2, money);
    SendWZMessage(targetid, COLOR_GREEN, szString);
    return 1;
}

CMD:setskin(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    new targetid, skinid;
    if (sscanf(params, "ui", targetid, skinid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Uso: /setskin [id] [skin]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Jugador no conectado o inexistente.");

    if (!Player[targetid][Logged])
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Ese jugador no esta logueado.");

    if (skinid < 1 || skinid > 310)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Skin fuera de rango (1-310).");

    SetPlayerSkin(targetid, skinid);
    Player[targetid][Skin] = skinid;

    new team, skin, Float:spawnX, Float:spawnY, Float:spawnZ, Float:angle;
    new WEAPON:weapon1, ammo1, WEAPON:weapon2, ammo2, WEAPON:weapon3, ammo3;
    GetSpawnInfo(targetid, team, skin,
                 spawnX, spawnY, spawnZ, angle,
                 weapon1, ammo1, weapon2, ammo2, weapon3, ammo3);
    SetSpawnInfo(targetid, team, skinid,
                 spawnX, spawnY, spawnZ, angle,
                 weapon1, ammo1, weapon2, ammo2, weapon3, ammo3);

    mysql_format(Connection, szQuery, sizeof szQuery,
                 "UPDATE `users` SET `skin` = %d WHERE `id` = %d",
                 skinid, Player[targetid][ID]);
    mysql_tquery(Connection, szQuery);

    GetPlayerName(targetid, szName, sizeof szName);
    GetPlayerName(playerid, szName2, sizeof szName2);
    format(szString, sizeof szString, "Has establecido la skin de %s a %d.", szName, skinid);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof szString, "%s ha establecido tu skin a %d.", szName2, skinid);
    SendWZMessage(targetid, COLOR_GREEN, szString);
    return 1;
}