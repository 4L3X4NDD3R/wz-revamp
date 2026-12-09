CMD:kickear(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 2)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    if (!Player[playerid][Duty])
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No puedes usar este comando fuera de servicio administrativo.");

    new targetid, razon[256];
    if (sscanf(params, "us[64]", targetid, razon))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Uso: /kickear [ID jugador] [razon]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Jugador no conectado o inexistente.");
    if (targetid == playerid)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No puedes kickearte a ti mismo.");
    if (Player[targetid][AdminLevel] >= Player[playerid][AdminLevel])
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No puedes kickear a un admin de igual o mayor rango.");

    new pname[MAX_PLAYER_NAME], tname[MAX_PLAYER_NAME];
    GetPlayerName(playerid,  pname, sizeof(pname));
    GetPlayerName(targetid, tname, sizeof(tname));

    format(szString, sizeof(szString), "Has kickeado a %s. Razon: %s", tname, razon);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof(szString), "%s ha sido kickeado por %s. Razon: %s", tname, pname, razon);
    SendClientMessageToAll(COLOR_CRIMSON, szString);

    SetTimerEx("KickPlayer", 100, false, "d", targetid);
    return 1;
}

CMD:habilitarclases(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 2)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    if (!Player[playerid][Duty])
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No puedes usar este comando fuera de servicio administrativo.");

    if (SpecialtiesEnabled)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Las especialidades ya estan habilitadas.");

    SpecialtiesEnabled = true;

    GetPlayerName(playerid, szName, sizeof(szName));
    format(szString, sizeof szString,
           "{00FF00}[ADMIN] %s ha habilitado las especialidades manualmente.",
           szName);
    SendClientMessageToAll(-1, szString);

    return 1;
}

CMD:spawnear(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 2)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    if (!Player[playerid][Duty])
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No puedes usar este comando fuera de servicio administrativo.");

    new targetid;
    if (sscanf(params, "d", targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Uso: /spawnear [ID jugador]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Jugador no conectado o inexistente.");

    SpawnPlayer(targetid);
    GetPlayerName(targetid, szName, sizeof(szName));
    GetPlayerName(playerid, szName2, sizeof(szName2));
    format(szString, sizeof(szString), "Has spawneado a %s", szName);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof(szString), "%s te ha spawneado", szName2);
    SendWZMessage(targetid, COLOR_GREEN, szString);

    return 1;
}

CMD:matar(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 2)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No tienes permisos para usar este comando.");

    if (!Player[playerid][Duty])
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "No puedes usar este comando fuera de servicio administrativo.");

    new targetid;
    if (sscanf(params, "d", targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Uso: /matar [ID jugador]");

    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Jugador no conectado o inexistente.");

    SetPlayerHealth(targetid, 0);
    GetPlayerName(targetid, szName, sizeof(szName));
    GetPlayerName(playerid, szName2, sizeof(szName2));
    format(szString, sizeof(szString), "Has matado a %s", szName);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    format(szString, sizeof(szString), "%s te ha matado", szName2);
    SendWZMessage(targetid, COLOR_GREEN, szString);

    return 1;
}