CMD:duty(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 1)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    Player[playerid][Duty] = !Player[playerid][Duty];

    if (Player[playerid][Duty])
    {
        GetPlayerName(playerid, szName, sizeof(szName));
        format(szString, sizeof(szString), "%s ha entrado en servicio administrativo.", szName);
        SendClientMessageToAll(0xFFD000, szString);
    }
    else
    {
        GetPlayerName(playerid, szName, sizeof(szName));
        format(szString, sizeof(szString), "%s ha salido de servicio administrativo.", szName);
        SendClientMessageToAll(0xFFD000, szString);
    }

    return 1;
}

CMD:ir(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 1)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    if (!Player[playerid][Duty])
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No puedes usar este comando fuera de servicio administrativo.");

    new targetid;
    if (sscanf(params, "u", targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Uso: /ir [ID jugador]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Jugador no conectado o inexistente.");
    if (targetid == playerid)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No puedes teletransportarte a ti mismo.");

    if ((RandomMode[playerid] == false && RandomMode[targetid] == true) || (RandomMode[playerid] == true && RandomMode[targetid] == false)) return SendWZMessage(playerid, COLOR_CRIMSON,
                "Debes estar en el mismo modo para poder teletransportarte.");

    new Float:pos[3];
    GetPlayerPos(targetid, pos[0], pos[1], pos[2]);
    SetPlayerPos(playerid, pos[0], pos[1], pos[2]);

    SetPlayerVirtualWorld(playerid, GetPlayerVirtualWorld(targetid));
    SetPlayerInterior(playerid, GetPlayerInterior(targetid));

    new pname[MAX_PLAYER_NAME], tname[MAX_PLAYER_NAME];
    GetPlayerName(playerid, pname, sizeof(pname));
    GetPlayerName(targetid, tname, sizeof(tname));

    format(szString, sizeof(szString), "Te has teletransportado a %s.", tname);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof(szString), "%s se ha teletransportado a tu posici??n.", pname);
    SendWZMessage(targetid, COLOR_GREEN, szString);

    return 1;
}

CMD:traer(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 1)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    if (!Player[playerid][Duty])
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No puedes usar este comando fuera de servicio administrativo.");

    new targetid;
    if (sscanf(params, "u", targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Uso: /traer [ID jugador]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Jugador no conectado o inexistente.");
    if (targetid == playerid)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No puedes traerte a ti mismo.");
    if ((RandomMode[playerid] == false && RandomMode[targetid] == true) || (RandomMode[playerid] == true && RandomMode[targetid] == false)) return SendWZMessage(playerid, COLOR_CRIMSON,
                "Debes estar en el mismo modo para poder teletransportarte.");

    new Float:pos[3];
    GetPlayerPos(playerid,  pos[0], pos[1], pos[2]);
    SetPlayerPos(targetid, pos[0], pos[1], pos[2]);

    SetPlayerVirtualWorld(targetid, GetPlayerVirtualWorld(playerid));
    SetPlayerInterior(targetid, GetPlayerInterior(playerid));

    new pname[MAX_PLAYER_NAME], tname[MAX_PLAYER_NAME];
    GetPlayerName(playerid, pname, sizeof(pname));
    GetPlayerName(targetid, tname, sizeof(tname));

    format(szString, sizeof(szString), "Has tra??do a %s a tu posici??n.", tname);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof(szString), "%s te ha tra??do a su posici??n.", pname);
    SendWZMessage(targetid, COLOR_GREEN, szString);

    return 1;
}

CMD:warn(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 1)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    new targetid, reason[64];
    if (sscanf(params, "us[64]", targetid, reason))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Uso: /warn [ID jugador] [razon]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Jugador no conectado o inexistente.");

    Player[targetid][Warnings]++;

    new pname[MAX_PLAYER_NAME], tname[MAX_PLAYER_NAME];
    GetPlayerName(playerid, pname, sizeof pname);
    GetPlayerName(targetid, tname, sizeof tname);

    format(szString, sizeof szString,
           "Has advertido a %s. Raz??n: %s (advertencia %d/3)",
           tname, reason, Player[targetid][Warnings]);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof szString,
           "%s te ha advertido. Raz??n: %s (Tienes %d/3 advertencias)",
           pname, reason, Player[targetid][Warnings]);
    SendWZMessage(targetid, COLOR_CRIMSON, szString);

    format(szString, sizeof szString,
           "%s ha sido advertido por %s (advertencia %d/3). Raz??n: %s",
           tname, pname, Player[targetid][Warnings], reason);
    SendClientMessageToAll(COLOR_CRIMSON, szString);

    if (Player[targetid][Warnings] >= 3)
    {
        Player[targetid][Warnings] = 0;

        format(szString, sizeof szString,
               "%s ha sido kickeado autom??ticamente (3/3 advertencias).",
               tname);
        SendClientMessageToAll(COLOR_CRIMSON, szString);

        SetTimerEx("KickPlayer", 100, false, "d", targetid);
    }

    /*
    mysql_format(Connection, query, sizeof query,
        "INSERT INTO Warnings (admin_id, player_id, reason, warn_count, date) \
         VALUES (%d, %d, '%e', %d, NOW())",
        Player[playerid][DBId], Player[targetid][DBId],
        reason, Player[targetid][Warnings]);
    mysql_tquery(Connection, query);
    */

    return 1;
}

CMD:a(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 1) return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes permisos para usar este comando.");
    if (isnull(params)) return SendClientMessage(playerid, -1, "Uso: /a [mensaje admin]");

    GetPlayerName(playerid, szName, sizeof(szName));

    if (Player[playerid][AdminLevel] == 1)
    {
        format(szString, sizeof(szString), "[MOD] %s:{EEEEEE} %s", szName, params);
        SendClientMessageToAll(0x0099FFFF, szString);
    }

    else if (Player[playerid][AdminLevel] == 2)
    {
        format(szString, sizeof(szString), "[ADMIN] %s:{EEEEEE} %s", szName, params);
        SendClientMessageToAll(0x00FA85FF, szString);
    }

    else if (Player[playerid][AdminLevel] == 3)
    {
        format(szString, sizeof(szString), "[DUE?O] %s:{EEEEEE} %s", szName, params);
        SendClientMessageToAll(0xffec00FF, szString);
    }

    return 1;
}

CMD:slap(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 1) return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes permisos para usar este comando.");
    if (isnull(params)) return SendClientMessage(playerid, -1, "Uso: /slap [ID jugador]");

    new targetid;
    if (sscanf(params, "u", targetid)) return SendWZMessage(playerid, COLOR_CRIMSON, "Uso: /slap [ID jugador]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid)) return SendWZMessage(playerid, COLOR_CRIMSON, "Jugador no conectado o inexistente.");
    if (targetid == playerid) return SendWZMessage(playerid, COLOR_CRIMSON, "No puedes slapparte a ti mismo.");

    new Float:pos[3];
    GetPlayerPos(playerid,  pos[0], pos[1], pos[2]);
    SetPlayerPos(targetid, pos[0], pos[1], pos[2] + 5.0);

    SetPlayerVirtualWorld(targetid, GetPlayerVirtualWorld(playerid));
    SetPlayerInterior(targetid, GetPlayerInterior(playerid));

    new pname[MAX_PLAYER_NAME], tname[MAX_PLAYER_NAME];
    GetPlayerName(playerid, pname, sizeof(pname));
    GetPlayerName(targetid, tname, sizeof(tname));

    format(szString, sizeof(szString), "Has slappado a %s.", tname);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof(szString), "%s te ha slappado.", pname);
    SendWZMessage(targetid, COLOR_GREEN, szString);

    return 1;
}

CMD:darVIP(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 1)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes permisos para usar este comando.");

    new targetid;
    if (sscanf(params, "u", targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON, "Uso: /darVIP [ID jugador]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON, "Jugador no conectado o inexistente.");

    if (Player[targetid][VIPLevel] >= 1)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Este jugador ya tiene VIP.");

    Player[targetid][VIPLevel] = 1;

    mysql_format(Connection, szQuery, sizeof szQuery,
                 "UPDATE `users` SET `vip_level` = 1 WHERE `id` = %d",
                 Player[targetid][ID]);
    mysql_tquery(Connection, szQuery);

    new pname[MAX_PLAYER_NAME], tname[MAX_PLAYER_NAME];
    GetPlayerName(playerid, pname, sizeof pname);
    GetPlayerName(targetid, tname, sizeof tname);

    format(szString, sizeof szString, "Has otorgado VIP a %s.", tname);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof szString, "%s te ha otorgado VIP.", pname);
    SendWZMessage(targetid, COLOR_GREEN, szString);

    return 1;
}

CMD:quitarVIP(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 1)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes permisos para usar este comando.");

    new targetid;
    if (sscanf(params, "u", targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON, "Uso: /quitarVIP [ID jugador]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON, "Jugador no conectado o inexistente.");

    if (Player[targetid][VIPLevel] < 1)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Este jugador no tiene VIP.");

    Player[targetid][VIPLevel] = 0;

    mysql_format(Connection, szQuery, sizeof szQuery,
                 "UPDATE `users` SET `vip_level` = 0 WHERE `id` = %d",
                 Player[targetid][ID]);
    mysql_tquery(Connection, szQuery);

    new pname[MAX_PLAYER_NAME], tname[MAX_PLAYER_NAME];
    GetPlayerName(playerid, pname, sizeof pname);
    GetPlayerName(targetid, tname, sizeof tname);

    format(szString, sizeof szString, "Has removido VIP de %s.", tname);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof szString, "%s te ha removido VIP.", pname);
    SendWZMessage(targetid, COLOR_CRIMSON, szString);

    return 1;
}

// Called from WzChat_ProcessText (chat_cef.pwn). 0 = handled.
stock AdminChat_OnText(playerid, text[])
{
    if (text[0] == '!')
    {
        GetPlayerName(playerid, szName, sizeof(szName));

        foreach (new i:Player)
        {
            if (Player[i][AdminLevel] >= 1)
            {
                format(szString, sizeof(szString), "[A-CHAT] %s:{EEEEEE} %s", szName, text[1]);
                SendClientMessage(i, 0x00FA60FF, szString);
            }
        }
        return 0;
    }
    return 1;
}
