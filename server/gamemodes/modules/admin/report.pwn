#include <pp-hooks>

#define MAX_REPORTS 50

enum E_SESSION_REPORTS
{
    ReporterID,
    TargetID,
    Reason[128]
}

new SessionReports[MAX_REPORTS][E_SESSION_REPORTS];

hook OnGameModeInit()
{
    for (new i = 0; i < MAX_REPORTS; i++)
    {
        SessionReports[i][ReporterID] = INVALID_PLAYER_ID;
    }
    return 1;
}

CMD:reportar(playerid, params[])
{
    if (!Player[playerid][Logged])
        return SendClientMessage(playerid, 0xFF0000FF, "Debes estar conectado para reportar.");

    new targetid, reason[64];
    if (sscanf(params, "us[64]", targetid, reason))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Uso: /reportar [ID jugador] [razon]");

    if (!IsPlayerConnected(targetid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Jugador no conectado o inexistente.");

    for (new i = 0; i < MAX_REPORTS; i++)
    {
        if (SessionReports[i][ReporterID] == playerid &&
                SessionReports[i][TargetID] == targetid &&
                !strcmp(SessionReports[i][Reason], reason, true))
        {
            return SendWZMessage(playerid, COLOR_CRIMSON,
                                 "Ya tienes un reporte abierto con este jugador.");
        }
    }

    for (new i = 0; i < MAX_REPORTS; i++)
    {
        if (SessionReports[i][ReporterID] == INVALID_PLAYER_ID)
        {
            SessionReports[i][ReporterID] = playerid;
            SessionReports[i][TargetID] = targetid;
            strcopy(SessionReports[i][Reason], reason, 128);
            return SendWZMessage(playerid, COLOR_GREEN, "Reporte abierto con éxito.");
        }
    }

    return SendWZMessage(playerid, COLOR_CRIMSON, "No hay espacio para más reportes.");
}
CMD:reportes(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 1)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Debes ser admin para ver los reportes.");

    new list[1024], line[144];
    list[0] = EOS;

    for (new i = 0; i < MAX_REPORTS; i++)
    {
        if (SessionReports[i][ReporterID] != INVALID_PLAYER_ID)
        {
            format(line, sizeof line,
                   "Reporte #%d | Rep: %d -> Tar: %d | %s\n",
                   i,
                   SessionReports[i][ReporterID],
                   SessionReports[i][TargetID],
                   SessionReports[i][Reason]);
            strcat(list, line);
        }
    }

    if (!strlen(list))
        return SendWZMessage(playerid, COLOR_CRIMSON, "No hay reportes abiertos.");

    new listitem, inputtext[128];
    if (!AwaitDialog(playerid, DIALOG_STYLE_LIST,
                "Reportes", list, "Atender", "Cerrar",
                listitem, inputtext))
        return 1;

    new reportid = listitem;

    if (SessionReports[reportid][ReporterID] == INVALID_PLAYER_ID)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Reporte inválido.");

    new rname[MAX_PLAYER_NAME], aname[MAX_PLAYER_NAME];
    GetPlayerName(SessionReports[reportid][ReporterID], rname, sizeof rname);
    GetPlayerName(playerid, aname, sizeof aname);

    format(szString, sizeof szString, "%s comenzó a atender tu reporte.", aname);
    SendWZMessage(SessionReports[reportid][ReporterID], COLOR_GREEN, szString);

    foreach (new i : Player)
    {
        if (Player[i][AdminLevel] > 0)
        {
            format(szString, sizeof szString,
                   "%s comenzó a atender el reporte de %s.",
                   aname, rname);
            SendWZMessage(i, COLOR_GREEN, szString);
        }
    }

    return 1;
}
