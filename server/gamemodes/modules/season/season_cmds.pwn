// Player and staff commands for seasons and the ODI terminal.

// During preseason the player-facing season commands answer as unknown commands.
CMD:odi(playerid, params[])
{
    #pragma unused params
    if (gPreseasonActive)
        return 0;
    Odi_Open(playerid);
    return 1;
}

CMD:temporada(playerid, params[])
{
    #pragma unused params
    if (gPreseasonActive)
        return 0;
    if (!Season_IsLogged(playerid))
        return 1;

    yield 1;
    new body[1024], line[192], listitem, inputtext[2];

    if (!gSeasonActive)
    {
        await mysql_aquery(Connection,
            "SELECT `name`, IFNULL(DATE_FORMAT(`starts_at`, '%d/%m/%Y'), '') AS `starts` FROM `seasons` \
             WHERE `status` = 'draft' ORDER BY (`starts_at` IS NULL) ASC, `starts_at` ASC, `id` ASC LIMIT 1");
        if (!IsPlayerConnected(playerid))
            return 1;

        strcopy(body, "{FFFFFF}No hay una temporada activa.\n\n", sizeof body);
        if (cache_num_rows())
        {
            new name[64], starts[16];
            cache_get_value_name(0, "name", name, sizeof name);
            cache_get_value_name(0, "starts", starts, sizeof starts);
            if (starts[0] != EOS)
                format(line, sizeof line, "{C8B560}Proxima:{FFFFFF} %s (%s)\n\n", name, starts);
            else
                format(line, sizeof line, "{C8B560}Proxima:{FFFFFF} %s (fecha por anunciar)\n\n", name);
            strcat(body, line);
        }
        strcat(body, "{9FD36B}El archivo publico de la ODI sigue disponible en /odi.");
        AwaitDialog(playerid, DIALOG_STYLE_MSGBOX, "Temporada", body, "Cerrar", "", listitem, inputtext);
        return 1;
    }

    new clanid = Season_ClanId(playerid);
    new influence = 0, position = 0, clanTag[16];
    Season_ClanTag(playerid, clanTag, sizeof clanTag);

    if (clanid > 0 && gChapterId != 0)
    {
        new query[384];
        mysql_format(Connection, query, sizeof query,
            "SELECT s.`influence`, (SELECT COUNT(*) + 1 FROM `season_clan_stats` x \
             WHERE x.`chapter_id` = s.`chapter_id` AND x.`influence` > s.`influence`) AS `position` \
             FROM `season_clan_stats` s WHERE s.`chapter_id` = %d AND s.`clan_id` = %d LIMIT 1",
            gChapterId, clanid);
        await mysql_aquery(Connection, query);
        if (!IsPlayerConnected(playerid) || !gSeasonActive)
            return 1;

        if (cache_num_rows())
        {
            cache_get_value_name_int(0, "influence", influence);
            cache_get_value_name_int(0, "position", position);
        }
    }

    format(body, sizeof body, "{C8B560}Temporada:{FFFFFF} %s\n", gSeasonName);
    if (gSeasonStartsAt[0] != EOS || gSeasonEndsAt[0] != EOS)
    {
        format(line, sizeof line, "{C8B560}Fechas:{FFFFFF} %s - %s\n", gSeasonStartsAt, gSeasonEndsAt);
        strcat(body, line);
    }
    if (gChapterId != 0)
        format(line, sizeof line, "{C8B560}Capitulo:{FFFFFF} %d de %d - %s\n\n", gChapterOrder, gChapterTotal, gChapterTitle);
    else
        format(line, sizeof line, "{C8B560}Capitulo:{FFFFFF} ninguno activo\n\n");
    strcat(body, line);

    format(line, sizeof line, "{C8B560}Tu influencia:{FFFFFF} %d (%d min conectado en la temporada)\n",
        SeasonPlayerInfluence[playerid], SeasonPlayerPresence[playerid]);
    strcat(body, line);

    if (clanid > 0)
    {
        if (position > 0)
            format(line, sizeof line, "{C8B560}Clan:{FFFFFF} [%s] influencia %d (puesto %d)\n", clanTag, influence, position);
        else
            format(line, sizeof line, "{C8B560}Clan:{FFFFFF} [%s] sin influencia en este capitulo\n", clanTag);
    }
    else
        format(line, sizeof line, "{C8B560}Clan:{FFFFFF} sin clan (tu influencia no suma a ningun clan)\n");
    strcat(body, line);

    format(line, sizeof line, "{C8B560}Multiplicador:{FFFFFF} x%.1f\n", gSeasonMult);
    strcat(body, line);
    Event_StatusLine(line, sizeof line);
    strcat(body, "{C8B560}Evento:{FFFFFF} ");
    strcat(body, line);
    strcat(body, "\n\n");
    strcat(body, "{9FD36B}/odi abre la terminal. /tranking muestra el ranking de clanes.");

    AwaitDialog(playerid, DIALOG_STYLE_MSGBOX, "Temporada", body, "Cerrar", "", listitem, inputtext);
    return 1;
}

CMD:tranking(playerid, params[])
{
    if (gPreseasonActive)
        return 0;
    if (!Season_IsLogged(playerid))
        return 1;

    yield 1;
    new body[1280], line[160], listitem, inputtext[2], caption[96];
    new query[640];

    if (!gSeasonActive)
    {
        await mysql_aquery(Connection,
            "SELECT ch.`sort_order`, ch.`title`, IFNULL(ch.`outcome`, '') AS `outcome`, IFNULL(c.`tag`, '') AS `tag`, se.`name` \
             FROM `season_chapters` ch JOIN `seasons` se ON se.`id` = ch.`season_id` \
             LEFT JOIN `clans` c ON c.`id` = ch.`winner_clan_id` \
             WHERE se.`id` = (SELECT x.`id` FROM `seasons` x WHERE x.`status` = 'finished' ORDER BY x.`finished_at` DESC, x.`id` DESC LIMIT 1) \
             ORDER BY ch.`sort_order` ASC");
        if (!IsPlayerConnected(playerid))
            return 1;

        new rows = cache_num_rows();
        if (rows == 0)
            return Season_Error(playerid, "No hay temporada activa ni temporadas anteriores.");

        new seasonName[64];
        cache_get_value_name(0, "name", seasonName, sizeof seasonName);
        format(caption, sizeof caption, "Ultima temporada: %s", seasonName);
        strcopy(body, "Capitulo\tTitulo\tGanador\tResultado\n", sizeof body);

        for (new r = 0; r < rows; r++)
        {
            new order, title[64], outcome[24], tag[12];
            cache_get_value_name_int(r, "sort_order", order);
            cache_get_value_name(r, "title", title, sizeof title);
            cache_get_value_name(r, "outcome", outcome, sizeof outcome);
            cache_get_value_name(r, "tag", tag, sizeof tag);
            if (tag[0] == EOS)
                strcopy(tag, "-", sizeof tag);
            if (outcome[0] == EOS)
                strcopy(outcome, "-", sizeof outcome);
            format(line, sizeof line, "%d\t%s\t%s\t%s\n", order, title, tag, outcome);
            strcat(body, line);
        }
        AwaitDialog(playerid, DIALOG_STYLE_TABLIST_HEADERS, caption, body, "Cerrar", "", listitem, inputtext);
        return 1;
    }

    new order = gChapterOrder;
    if (params[0] != EOS)
        order = strval(params);
    if (order <= 0)
        return Season_Error(playerid, "Uso: /tranking [capitulo]");

    mysql_format(Connection, query, sizeof query,
        "SELECT c.`tag`, c.`name`, s.`influence`, s.`presence_minutes`, \
         (SELECT COUNT(*) FROM `users` u WHERE u.`clan_id` = s.`clan_id` \
            AND u.`last_login` >= NOW() - INTERVAL %d DAY) AS `active_members` \
         FROM `season_clan_stats` s JOIN `clans` c ON c.`id` = s.`clan_id` \
         JOIN `season_chapters` ch ON ch.`id` = s.`chapter_id` \
         WHERE ch.`season_id` = %d AND ch.`sort_order` = %d \
         ORDER BY s.`influence` DESC, s.`presence_minutes` DESC LIMIT %d",
        SEASON_ACTIVE_MEMBER_DAYS, gSeasonId, order, SEASON_RANKING_LIMIT);
    await mysql_aquery(Connection, query);
    if (!IsPlayerConnected(playerid))
        return 1;

    new rows = cache_num_rows();
    if (rows == 0)
    {
        format(line, sizeof line, "Ningun clan tiene influencia en el capitulo %d todavia.", order);
        return Season_Error(playerid, line);
    }

    format(caption, sizeof caption, "Ranking - capitulo %d", order);
    strcopy(body, "Clan\tInfluencia\tPor miembro activo\tPresencia\n", sizeof body);
    for (new r = 0; r < rows; r++)
    {
        new tag[12], name[32], influence, presence, members;
        cache_get_value_name(r, "tag", tag, sizeof tag);
        cache_get_value_name(r, "name", name, sizeof name);
        cache_get_value_name_int(r, "influence", influence);
        cache_get_value_name_int(r, "presence_minutes", presence);
        cache_get_value_name_int(r, "active_members", members);
        if (members < 1)
            members = 1;

        format(line, sizeof line, "#%d [%s] %s\t%d\t%d\t%d min\n", r + 1, tag, name, influence, influence / members, presence);
        strcat(body, line);
    }
    AwaitDialog(playerid, DIALOG_STYLE_TABLIST_HEADERS, caption, body, "Cerrar", "", listitem, inputtext);
    return 1;
}

CMD:ttemporadas(playerid, params[])
{
    #pragma unused params
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);

    yield 1;
    await mysql_aquery(Connection,
        "SELECT s.`id`, s.`name`, s.`status`, \
         (SELECT COUNT(*) FROM `season_chapters` c WHERE c.`season_id` = s.`id`) AS `chapters` \
         FROM `seasons` s ORDER BY s.`id` DESC LIMIT 15");
    if (!IsPlayerConnected(playerid))
        return 1;

    new rows = cache_num_rows();
    if (rows == 0)
        return Season_Error(playerid, "No hay temporadas cargadas en la base de datos.");

    new body[1280], line[128], listitem, inputtext[2];
    strcopy(body, "ID\tNombre\tEstado\tCapitulos\n", sizeof body);
    for (new r = 0; r < rows; r++)
    {
        new id, name[64], status[12], chapters;
        cache_get_value_name_int(r, "id", id);
        cache_get_value_name(r, "name", name, sizeof name);
        cache_get_value_name(r, "status", status, sizeof status);
        cache_get_value_name_int(r, "chapters", chapters);
        format(line, sizeof line, "%d\t%s\t%s\t%d\n", id, name, status, chapters);
        strcat(body, line);
    }
    AwaitDialog(playerid, DIALOG_STYLE_TABLIST_HEADERS, "Temporadas", body, "Cerrar", "", listitem, inputtext);
    return 1;
}

CMD:tiniciar(playerid, params[])
{
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);

    new seasonid;
    if (sscanf(params, "d", seasonid) || seasonid <= 0)
        return Season_Error(playerid, "Uso: /tiniciar <id> (ver /ttemporadas)");
    if (gSeasonActive)
        return Season_Error(playerid, "Ya hay una temporada activa. Cierrala con /tcerrar.");

    yield 1;
    new query[768];
    mysql_format(Connection, query, sizeof query,
        "SELECT s.`status`, s.`name`, IFNULL(c.`id`, 0) AS `chapter_id`, IFNULL(c.`title`, '') AS `chapter_title`, \
         IFNULL((SELECT b.`code` FROM `season_branches` b WHERE b.`chapter_id` = c.`id` AND b.`required_outcome` IS NULL \
            ORDER BY b.`id` LIMIT 1), '') AS `branch`, \
         (SELECT COUNT(*) FROM `seasons` x WHERE x.`status` = 'active') AS `active_count` \
         FROM `seasons` s LEFT JOIN `season_chapters` c ON c.`season_id` = s.`id` \
            AND c.`sort_order` = (SELECT MIN(y.`sort_order`) FROM `season_chapters` y WHERE y.`season_id` = s.`id`) \
         WHERE s.`id` = %d LIMIT 1",
        seasonid);
    await mysql_aquery(Connection, query);
    if (!IsPlayerConnected(playerid))
        return 1;

    if (!cache_num_rows())
        return Season_Error(playerid, "Esa temporada no existe.");

    new status[12], name[64], chapterTitle[64], branch[32], chapterid, activeCount;
    cache_get_value_name(0, "status", status, sizeof status);
    cache_get_value_name(0, "name", name, sizeof name);
    cache_get_value_name_int(0, "chapter_id", chapterid);
    cache_get_value_name(0, "chapter_title", chapterTitle, sizeof chapterTitle);
    cache_get_value_name(0, "branch", branch, sizeof branch);
    cache_get_value_name_int(0, "active_count", activeCount);

    if (strcmp(status, "draft") != 0)
        return Season_Error(playerid, "Solo se pueden iniciar temporadas en estado draft.");
    if (activeCount > 0)
        return Season_Error(playerid, "La base de datos ya tiene una temporada activa. Usa /trecargar.");
    if (chapterid == 0)
        return Season_Error(playerid, "La temporada no tiene capitulos.");

    new body[512], listitem, inputtext[2], branchLabel[32];
    if (branch[0] != EOS)
        strcopy(branchLabel, branch, sizeof branchLabel);
    else
        strcopy(branchLabel, "-", sizeof branchLabel);
    format(body, sizeof body,
        "{FFFFFF}Vas a iniciar la temporada {C8B560}%s{FFFFFF}.\n\nPrimer capitulo: %s\nRama: %s\n\n\
Se anunciara a todo el servidor y se cerrara la pre-temporada si hay una.\n\
Vuelven a cero en todas las cuentas: dinero, kills, muertes, score, capturas, perks e influencia.",
        name, chapterTitle, branchLabel);
    if (!AwaitDialog(playerid, DIALOG_STYLE_MSGBOX, "Iniciar temporada", body, "Iniciar", "Cancelar", listitem, inputtext))
        return 1;
    if (!IsPlayerConnected(playerid) || !Season_HasStaffLevel(playerid, 3))
        return 1;
    if (gSeasonActive)
        return Season_Error(playerid, "Ya hay una temporada activa.");

    Season_Activate(seasonid, chapterid, branch);

    new adminName[MAX_PLAYER_NAME];
    Season_AccountName(playerid, adminName, sizeof adminName);
    printf("[season] %s activated season %d", adminName, seasonid);
    return 1;
}

CMD:tcerrar(playerid, params[])
{
    #pragma unused params
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);
    if (!gSeasonActive)
        return Season_Error(playerid, "No hay una temporada activa.");

    yield 1;
    new body[256], listitem, inputtext[2];
    format(body, sizeof body,
        "{FFFFFF}Vas a cerrar la temporada {C8B560}%s{FFFFFF}.\n\nEl capitulo abierto queda resuelto sin ganador.\nEsta accion no se puede deshacer.",
        gSeasonName);
    if (!AwaitDialog(playerid, DIALOG_STYLE_MSGBOX, "Cerrar temporada", body, "Cerrar", "Cancelar", listitem, inputtext))
        return 1;
    if (!IsPlayerConnected(playerid) || !Season_HasStaffLevel(playerid, 3))
        return 1;
    if (!gSeasonActive)
        return Season_Error(playerid, "No hay una temporada activa.");

    new seasonid = gSeasonId;
    Season_Finish();

    new adminName[MAX_PLAYER_NAME];
    Season_AccountName(playerid, adminName, sizeof adminName);
    printf("[season] %s finished season %d", adminName, seasonid);
    return 1;
}

CMD:trecargar(playerid, params[])
{
    #pragma unused params
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);

    Season_LoadActive(SEASON_LOAD_RELOAD, 0);
    Preseason_Load();
    Season_Msg(playerid, "Estado de temporada recargado desde la base de datos.");
    return 1;
}

CMD:tmult(playerid, params[])
{
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);

    new Float:value;
    if (sscanf(params, "f", value))
        return Season_Error(playerid, "Uso: /tmult <valor> (ej: 1.5)");

    if (value < SEASON_MIN_MULT)
        value = SEASON_MIN_MULT;
    if (value > SEASON_MAX_MULT)
        value = SEASON_MAX_MULT;
    gSeasonMult = value;

    new line[96];
    format(line, sizeof line, "Multiplicador de temporada: x%.1f", gSeasonMult);
    Season_MsgAll(line);
    return 1;
}

CMD:tresolver(playerid, params[])
{
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);
    if (!gSeasonActive || gChapterId == 0)
        return Season_Error(playerid, "No hay un capitulo activo.");

    new clanid, outcome[24];
    if (sscanf(params, "ds[24]", clanid, outcome) || clanid < 0)
        return Season_Error(playerid, "Uso: /tresolver <clanid ganador, 0 = ninguno> <resultado>");

    for (new i = 0; outcome[i] != EOS; i++)
    {
        outcome[i] = toupper(outcome[i]);
        if (!((outcome[i] >= 'A' && outcome[i] <= 'Z') || (outcome[i] >= '0' && outcome[i] <= '9') || outcome[i] == '_'))
            return Season_Error(playerid, "El resultado solo admite letras, numeros y guion bajo.");
    }

    yield 1;
    new clanTag[12];
    strcopy(clanTag, "-", sizeof clanTag);
    if (clanid > 0)
    {
        new query[128];
        mysql_format(Connection, query, sizeof query, "SELECT `tag` FROM `clans` WHERE `id` = %d LIMIT 1", clanid);
        await mysql_aquery(Connection, query);
        if (!IsPlayerConnected(playerid))
            return 1;
        if (!cache_num_rows())
            return Season_Error(playerid, "Ese clan no existe.");
        cache_get_value_name(0, "tag", clanTag, sizeof clanTag);
    }

    new body[320], listitem, inputtext[2];
    new chapterid = gChapterId;
    format(body, sizeof body,
        "{FFFFFF}Capitulo %d: %s\n\nGanador: {C8B560}%s{FFFFFF}\nResultado: {C8B560}%s{FFFFFF}\n\n\
Se activara el siguiente capitulo (o se cerrara la temporada si es el ultimo).",
        gChapterOrder, gChapterTitle, clanTag, outcome);
    if (!AwaitDialog(playerid, DIALOG_STYLE_MSGBOX, "Resolver capitulo", body, "Resolver", "Cancelar", listitem, inputtext))
        return 1;
    if (!IsPlayerConnected(playerid) || !Season_HasStaffLevel(playerid, 3))
        return 1;
    if (!gSeasonActive || gChapterId != chapterid)
        return Season_Error(playerid, "El capitulo cambio mientras confirmabas.");

    new line[144];
    if (clanid > 0)
        format(line, sizeof line, "Capitulo %d resuelto. Ganador: [%s]. Resultado: %s.", gChapterOrder, clanTag, outcome);
    else
        format(line, sizeof line, "Capitulo %d resuelto sin ganador. Resultado: %s.", gChapterOrder, outcome);
    Season_MsgAll(line);

    Season_ResolveChapter(clanid, outcome);
    return 1;
}

CMD:todiacceso(playerid, params[])
{
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);

    new clanid, docid, fragorder;
    if (sscanf(params, "ddI(0)", clanid, docid, fragorder) || clanid <= 0 || docid <= 0 || fragorder < 0)
        return Season_Error(playerid, "Uso: /todiacceso <clanid> <docid> [fragmento, 0 = completo]");

    yield 1;
    new query[512];
    mysql_format(Connection, query, sizeof query,
        "SELECT d.`code`, d.`category`, \
         (SELECT COUNT(*) FROM `clans` c WHERE c.`id` = %d) AS `clan_ok`, \
         (SELECT COUNT(*) FROM `odi_fragments` f WHERE f.`document_id` = d.`id` AND f.`sort_order` = %d) AS `frag_ok` \
         FROM `odi_documents` d WHERE d.`id` = %d LIMIT 1",
        clanid, fragorder, docid);
    await mysql_aquery(Connection, query);
    if (!IsPlayerConnected(playerid))
        return 1;

    if (!cache_num_rows())
        return Season_Error(playerid, "Ese documento no existe.");

    new code[32], category[16], clanOk, fragOk;
    cache_get_value_name(0, "code", code, sizeof code);
    cache_get_value_name(0, "category", category, sizeof category);
    cache_get_value_name_int(0, "clan_ok", clanOk);
    cache_get_value_name_int(0, "frag_ok", fragOk);

    if (clanOk == 0)
        return Season_Error(playerid, "Ese clan no existe.");
    if (strcmp(category, "lore") == 0)
        return Season_Error(playerid, "Los documentos de lore ya son publicos.");
    if (fragorder > 0 && fragOk == 0)
        return Season_Error(playerid, "Ese fragmento no existe en el documento.");

    mysql_format(Connection, query, sizeof query,
        "INSERT IGNORE INTO `odi_access` (`clan_id`, `document_id`, `fragment_order`, `source`) VALUES (%d, %d, %d, 'staff')",
        clanid, docid, fragorder);
    mysql_tquery(Connection, query, "", "");

    Odi_NotifyUnlock(clanid, docid, fragorder, code);

    new line[144];
    if (fragorder == 0)
        format(line, sizeof line, "Acceso completo a %s otorgado al clan %d.", code, clanid);
    else
        format(line, sizeof line, "Fragmento %d de %s otorgado al clan %d.", fragorder, code, clanid);
    Season_Msg(playerid, line);
    return 1;
}

CMD:tcine(playerid, params[])
{
    if (!Season_HasStaffLevel(playerid, 2))
        return Season_Error(playerid, SEASON_DENY_TEXT);
    if (!gSeasonActive)
        return Season_Error(playerid, "No hay una temporada activa.");

    new code[48];
    if (sscanf(params, "s[48]", code))
        return Season_Error(playerid, "Uso: /tcine <codigo> (ej: cap1_intro)");

    if (Season_QueueCinematic(gSeasonId, code))
        Season_Msg(playerid, "Cinematica en cola.");
    else
        Season_Error(playerid, "No se pudo encolar la cinematica.");
    return 1;
}

/* ------------------------------------------------------------------ */
/*  Season events                                                      */
/* ------------------------------------------------------------------ */

stock Event_ParseType(const text[])
{
    if (!strcmp(text, "signal", true) || !strcmp(text, "antena", true))
        return EV_TYPE_SIGNAL;
    if (!strcmp(text, "truck", true) || !strcmp(text, "camion", true))
        return EV_TYPE_TRUCK;
    if (!strcmp(text, "hvt", true))
        return EV_TYPE_HVT;
    return EV_TYPE_NONE;
}

stock bool:Season_NormalizeOutcome(outcome[])
{
    for (new i = 0; outcome[i] != EOS; i++)
    {
        outcome[i] = toupper(outcome[i]);
        if (!((outcome[i] >= 'A' && outcome[i] <= 'Z') || (outcome[i] >= '0' && outcome[i] <= '9') || outcome[i] == '_'))
            return false;
    }
    return true;
}

CMD:tevento(playerid, params[])
{
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);
    if (!gSeasonActive)
        return Season_Error(playerid, "No hay una temporada activa.");

    new typeStr[8], spotid;
    if (sscanf(params, "s[8]I(0)", typeStr, spotid))
        return Season_Error(playerid, "Uso: /tevento <signal|truck|hvt> [lugar, 0 = azar]");

    if (!strcmp(typeStr, "mini", true) || !strcmp(typeStr, "canon", true))
        return Season_Error(playerid, "Mini y canonico se abren con /tregistro. signal, truck y hvt son solo el horario.");

    new type = Event_ParseType(typeStr);
    if (type == EV_TYPE_NONE)
        return Season_Error(playerid, "Tipo invalido. Usa signal, truck o hvt.");

    if (spotid < 0)
        return Season_Error(playerid, "El lugar no puede ser negativo.");
    if (Event_IsRunning() || gEvStarting)
        return Season_Error(playerid, "Ya hay un evento en curso (/teventocancelar).");

    Event_Request(type, spotid, EV_KIND_HOURLY, 0, 0, "", playerid, true);
    Season_Msg(playerid, "Buscando lugar para el evento...");

    new adminName[MAX_PLAYER_NAME];
    Season_AccountName(playerid, adminName, sizeof adminName);
    printf("[event] %s requested %s spot %d", adminName, EvTypeCodes[type], spotid);
    return 1;
}

CMD:tregistro(playerid, params[])
{
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);
    if (!gSeasonActive)
        return Season_Error(playerid, "No hay una temporada activa.");
    if (!params[0])
        return Manual_Show(playerid);

    new action[12], rest[64];
    if (sscanf(params, "s[12]S()[64]", action, rest))
        return Season_Error(playerid, "Uso: /tregistro [ver | abrir <mini|canon> <nombre> | sumar <clanid> <puntos> | cerrar [clanid] [resultado] | cancelar]");

    if (!strcmp(action, "ver", true))
        return Manual_Show(playerid);

    if (!strcmp(action, "abrir", true))
    {
        new kindStr[8], name[48], kind;
        if (sscanf(rest, "s[8]s[48]", kindStr, name))
            return Season_Error(playerid, "Uso: /tregistro abrir <mini|canon> <nombre>");
        if (!strcmp(kindStr, "mini", true))
            kind = EV_KIND_MINI;
        else if (!strcmp(kindStr, "canon", true))
            kind = EV_KIND_CANON;
        else
            return Season_Error(playerid, "La clase es mini o canon.");
        return Manual_Open(playerid, kind, name);
    }

    if (!strcmp(action, "sumar", true))
    {
        new clanid, points;
        if (sscanf(rest, "ii", clanid, points) || clanid <= 0 || points == 0)
            return Season_Error(playerid, "Uso: /tregistro sumar <clanid> <puntos>");
        return Manual_Add(playerid, clanid, points);
    }

    if (!strcmp(action, "cerrar", true))
    {
        new clanid, outcome[24];
        clanid = 0;
        outcome[0] = EOS;
        if (rest[0])
        {
            if (sscanf(rest, "iS()[24]", clanid, outcome))
            {
                clanid = 0;
                if (sscanf(rest, "s[24]", outcome))
                    return Season_Error(playerid, "Uso: /tregistro cerrar [clanid] [resultado]");
            }
            if (!Season_NormalizeOutcome(outcome))
                return Season_Error(playerid, "El resultado solo admite letras, numeros y guion bajo.");
        }
        return Manual_Close(playerid, clanid, outcome);
    }

    if (!strcmp(action, "cancelar", true))
        return Manual_Cancel(playerid);

    return Season_Error(playerid, "Uso: /tregistro [ver | abrir <mini|canon> <nombre> | sumar <clanid> <puntos> | cerrar [clanid] [resultado] | cancelar]");
}

CMD:teventocancelar(playerid, params[])
{
    #pragma unused params
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);
    if (!Event_IsRunning())
        return Season_Error(playerid, "No hay un evento en curso.");

    Event_End("cancelled", "El staff cancelo el evento en curso.");
    return 1;
}

CMD:teventopos(playerid, params[])
{
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);

    new typeStr[8], name[48];
    if (sscanf(params, "s[8]s[48]", typeStr, name))
        return Season_Error(playerid, "Uso: /teventopos <signal|truck|hvt> <nombre del lugar>");

    new type = Event_ParseType(typeStr);
    if (type == EV_TYPE_NONE)
        return Season_Error(playerid, "Tipo invalido. Usa signal, truck o hvt.");
    if (GetPlayerVirtualWorld(playerid) != 0 || GetPlayerInterior(playerid) != 0)
        return Season_Error(playerid, "Solo se pueden guardar lugares en el mundo principal.");

    new Float:x, Float:y, Float:z, Float:a;
    if (IsPlayerInAnyVehicle(playerid))
    {
        new vehicleid = GetPlayerVehicleID(playerid);
        GetVehiclePos(vehicleid, x, y, z);
        GetVehicleZAngle(vehicleid, a);
    }
    else
    {
        GetPlayerPos(playerid, x, y, z);
        GetPlayerFacingAngle(playerid, a);
    }

    yield 1;
    new boundary = GetActiveBoundaryID();
    new query[384];
    mysql_format(Connection, query, sizeof query,
        "INSERT INTO `season_event_spots` (`type`, `boundary_id`, `name`, `x`, `y`, `z`, `a`) \
         VALUES ('%e', %d, '%e', %f, %f, %f, %f)",
        EvTypeCodes[type], boundary, name, x, y, z, a);
    await mysql_aquery(Connection, query);
    if (!IsPlayerConnected(playerid))
        return 1;

    new line[144], spotid = cache_insert_id();
    format(line, sizeof line, "Lugar #%d (%s) guardado en el condado %d: %s.", spotid, EvTypeCodes[type], boundary, name);
    Season_Msg(playerid, line);
    if (type == EV_TYPE_TRUCK)
    {
        format(line, sizeof line, "Anda al punto de entrega y usa /teventodest %d.", spotid);
        Season_Msg(playerid, line);
    }
    return 1;
}

CMD:teventodest(playerid, params[])
{
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);

    new spotid;
    if (sscanf(params, "d", spotid) || spotid <= 0)
        return Season_Error(playerid, "Uso: /teventodest <lugar> (en el punto de entrega)");
    if (GetPlayerVirtualWorld(playerid) != 0 || GetPlayerInterior(playerid) != 0)
        return Season_Error(playerid, "Solo se pueden guardar destinos en el mundo principal.");

    new Float:x, Float:y, Float:z;
    GetPlayerPos(playerid, x, y, z);

    yield 1;
    new query[256];
    mysql_format(Connection, query, sizeof query,
        "UPDATE `season_event_spots` SET `dest_x` = %f, `dest_y` = %f, `dest_z` = %f WHERE `id` = %d AND `type` = 'truck'",
        x, y, z, spotid);
    await mysql_aquery(Connection, query);
    if (!IsPlayerConnected(playerid))
        return 1;

    if (cache_affected_rows() == 0)
        return Season_Error(playerid, "Ese lugar no existe o no es de tipo truck.");
    Season_Msg(playerid, "Destino del camion guardado.");
    return 1;
}

CMD:teventos(playerid, params[])
{
    #pragma unused params
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);

    new status[128];
    Event_StatusLine(status, sizeof status);
    Season_Msg(playerid, status);

    yield 1;
    new boundary = GetActiveBoundaryID();
    new query[256];
    mysql_format(Connection, query, sizeof query,
        "SELECT `id`, `type`, `name`, `enabled`, (`dest_x` IS NOT NULL) AS `has_dest` \
         FROM `season_event_spots` WHERE `boundary_id` = %d ORDER BY `type`, `id` LIMIT 40",
        boundary);
    await mysql_aquery(Connection, query);
    if (!IsPlayerConnected(playerid))
        return 1;

    new rows = cache_num_rows();
    if (rows == 0)
    {
        format(status, sizeof status, "No hay lugares de evento en el condado %d. Usa /teventopos.", boundary);
        return Season_Error(playerid, status);
    }

    new body[1600], line[112], caption[48], listitem, inputtext[2];
    format(caption, sizeof caption, "Lugares de evento - condado %d", boundary);
    strcopy(body, "ID\tTipo\tNombre\tEstado\n", sizeof body);
    for (new r = 0; r < rows; r++)
    {
        new id, enabled, hasDest, type[8], name[48], stateLabel[16];
        cache_get_value_name_int(r, "id", id);
        cache_get_value_name(r, "type", type, sizeof type);
        cache_get_value_name(r, "name", name, sizeof name);
        cache_get_value_name_int(r, "enabled", enabled);
        cache_get_value_name_int(r, "has_dest", hasDest);

        if (!enabled)
            strcopy(stateLabel, "apagado", sizeof stateLabel);
        else if (!strcmp(type, "truck") && !hasDest)
            strcopy(stateLabel, "sin destino", sizeof stateLabel);
        else
            strcopy(stateLabel, "listo", sizeof stateLabel);

        format(line, sizeof line, "%d\t%s\t%s\t%s\n", id, type, name, stateLabel);
        strcat(body, line);
    }
    AwaitDialog(playerid, DIALOG_STYLE_TABLIST_HEADERS, caption, body, "Cerrar", "", listitem, inputtext);
    return 1;
}

CMD:teventoauto(playerid, params[])
{
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);

    new value;
    if (sscanf(params, "d", value) || value < 0 || value > 1)
        return Season_Error(playerid, "Uso: /teventoauto <0|1>");

    gEvAuto = (value == 1);
    if (gEvAuto)
        Season_Msg(playerid, "Eventos por hora activados.");
    else
        Season_Msg(playerid, "Eventos por hora pausados.");
    return 1;
}
