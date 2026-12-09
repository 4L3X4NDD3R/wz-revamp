// Preseason: a named, staff-controlled phase before the first season. Invisible to players:
// gSeasonActive stays false, so every season system (events, influence, perks, story, ODI) stays off,
// season commands answer as unknown and the server plays like it did before seasons existed.
// Only one of preseason or season can be active.

forward Preseason_OnLoad(reportto);

new bool:gPreseasonActive = false;
new gPreseasonId = 0;
new gPreseasonName[64];
new gPreseasonStartedAt[16];

stock Preseason_CreateTable()
{
    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `season_preseasons` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `name` VARCHAR(64) NOT NULL,\
        `status` ENUM('active','finished') NOT NULL DEFAULT 'active',\
        `started_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,\
        `finished_at` DATETIME DEFAULT NULL,\
        INDEX `idx_season_preseasons_status` (`status`))", "", "");
    return 1;
}

stock bool:Preseason_IsActive()
{
    return gPreseasonActive;
}

stock Preseason_ClearState()
{
    gPreseasonActive = false;
    gPreseasonId = 0;
    gPreseasonName[0] = EOS;
    gPreseasonStartedAt[0] = EOS;
    return 1;
}

// A real season in the database always wins over a leftover preseason row.
// reportto is the staff player that gets the result, or INVALID_PLAYER_ID.
stock Preseason_Load(reportto = INVALID_PLAYER_ID)
{
    mysql_tquery(Connection,
        "SELECT `id`, `name`, DATE_FORMAT(`started_at`, '%d/%m/%Y') AS `started` FROM `season_preseasons` \
         WHERE `status` = 'active' AND NOT EXISTS (SELECT 1 FROM `seasons` WHERE `status` = 'active') \
         ORDER BY `id` DESC LIMIT 1",
        "Preseason_OnLoad", "i", reportto);
    return 1;
}

public Preseason_OnLoad(reportto)
{
    if (!cache_num_rows() || gSeasonActive)
    {
        Preseason_ClearState();
        return 1;
    }

    cache_get_value_name_int(0, "id", gPreseasonId);
    cache_get_value_name(0, "name", gPreseasonName, sizeof gPreseasonName);
    cache_get_value_name(0, "started", gPreseasonStartedAt, sizeof gPreseasonStartedAt);
    gPreseasonActive = true;
    printf("[preseason] active %d", gPreseasonId);

    if (reportto != INVALID_PLAYER_ID && IsPlayerConnected(reportto))
    {
        new line[144];
        format(line, sizeof line, "Pre-temporada \"%s\" abierta (id %d).", gPreseasonName, gPreseasonId);
        Season_Msg(reportto, line);
    }
    return 1;
}

stock Preseason_Start(const name[], reportto)
{
    new query[192];
    mysql_format(Connection, query, sizeof query,
        "INSERT INTO `season_preseasons` (`name`) VALUES ('%e')", name);
    mysql_tquery(Connection, query, "", "");
    Preseason_Load(reportto);
    return 1;
}

// Called by Season_Activate and by staff. Closes every active row, not only the loaded one.
stock Preseason_Finish()
{
    mysql_tquery(Connection,
        "UPDATE `season_preseasons` SET `status` = 'finished', `finished_at` = NOW() WHERE `status` = 'active'", "", "");

    if (!gPreseasonActive)
        return 0;

    printf("[preseason] finished %d", gPreseasonId);
    Preseason_ClearState();
    return 1;
}

CMD:tpretemporada(playerid, params[])
{
    if (!Season_HasStaffLevel(playerid, 3))
        return 0;

    new adminName[MAX_PLAYER_NAME];
    Season_AccountName(playerid, adminName, sizeof adminName);

    if (!strcmp(params, "cerrar", true))
    {
        if (!gPreseasonActive)
            return Season_Error(playerid, "No hay una pre-temporada activa.");

        new id = gPreseasonId;
        Preseason_Finish();
        Season_Msg(playerid, "Pre-temporada cerrada.");
        printf("[preseason] %s finished preseason %d", adminName, id);
        return 1;
    }

    if (params[0] == EOS || strlen(params) > 60)
        return Season_Error(playerid, "Uso: /tpretemporada <nombre> | /tpretemporada cerrar");
    if (gSeasonActive)
        return Season_Error(playerid, "Hay una temporada activa. Cierrala con /tcerrar antes de abrir una pre-temporada.");
    if (gPreseasonActive)
        return Season_Error(playerid, "Ya hay una pre-temporada activa. Cierrala con /tpretemporada cerrar.");

    Preseason_Start(params, playerid);
    printf("[preseason] %s started preseason", adminName);
    return 1;
}
