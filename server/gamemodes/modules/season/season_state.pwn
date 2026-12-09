// Season and chapter lifecycle. State only changes through staff commands
// (/tiniciar, /tcerrar, /tresolver); dates in `seasons` are informative.

forward Season_OnLoadActive(mode, extra);
forward Season_OnNextChapter(seasonid, oldchapterid, oldorder, const outcome[]);

stock Season_LoadActive(mode, extra)
{
    mysql_tquery(Connection,
        "SELECT s.`id`, s.`name`, \
         IFNULL(DATE_FORMAT(s.`starts_at`, '%d/%m/%Y'), '') AS `starts`, \
         IFNULL(DATE_FORMAT(s.`ends_at`, '%d/%m/%Y'), '') AS `ends`, \
         IFNULL(c.`id`, 0) AS `chapter_id`, IFNULL(c.`sort_order`, 0) AS `chapter_order`, \
         IFNULL(c.`title`, '') AS `chapter_title`, IFNULL(c.`active_branch`, '') AS `branch`, \
         (SELECT COUNT(*) FROM `season_chapters` x WHERE x.`season_id` = s.`id`) AS `chapter_total` \
         FROM `seasons` s \
         LEFT JOIN `season_chapters` c ON c.`season_id` = s.`id` AND c.`status` = 'active' \
         WHERE s.`status` = 'active' ORDER BY s.`id` DESC, c.`sort_order` ASC LIMIT 1",
        "Season_OnLoadActive", "ii", mode, extra);
    return 1;
}

stock Season_ClearState()
{
    gSeasonActive = false;
    gSeasonId = 0;
    gSeasonName[0] = EOS;
    gSeasonStartsAt[0] = EOS;
    gSeasonEndsAt[0] = EOS;
    gChapterId = 0;
    gChapterOrder = 0;
    gChapterTotal = 0;
    gChapterTitle[0] = EOS;
    gChapterBranch[0] = EOS;
    return 1;
}

public Season_OnLoadActive(mode, extra)
{
    new bool:wasActive = gSeasonActive;
    new oldSeasonId = gSeasonId;

    if (!cache_num_rows())
    {
        if (wasActive)
        {
            Season_StopRuntime();
            Season_ClearPlayers();
            Season_ClearState();
            CallLocalFunction("OnSeasonStateChanged", "ii", oldSeasonId, 0);
        }
        print("[season] no active season");
        return 1;
    }

    cache_get_value_name_int(0, "id", gSeasonId);
    cache_get_value_name(0, "name", gSeasonName, sizeof gSeasonName);
    cache_get_value_name(0, "starts", gSeasonStartsAt, sizeof gSeasonStartsAt);
    cache_get_value_name(0, "ends", gSeasonEndsAt, sizeof gSeasonEndsAt);
    cache_get_value_name_int(0, "chapter_id", gChapterId);
    cache_get_value_name_int(0, "chapter_order", gChapterOrder);
    cache_get_value_name(0, "chapter_title", gChapterTitle, sizeof gChapterTitle);
    cache_get_value_name(0, "branch", gChapterBranch, sizeof gChapterBranch);
    cache_get_value_name_int(0, "chapter_total", gChapterTotal);
    gSeasonActive = true;
    Preseason_ClearState();

    Season_StartRuntime();
    printf("[season] active season %d chapter %d branch %s", gSeasonId, gChapterOrder, gChapterBranch);

    new line[144], code[48];
    switch (mode)
    {
        case SEASON_LOAD_ACTIVATED:
        {
            Season_ResetEconomy(gSeasonId);
            Season_LoadConnectedPlayers();

            format(line, sizeof line, "Comenzo la temporada \"%s\".", gSeasonName);
            Season_MsgAll(line);
            Season_MsgAll("Dinero, kills, score, capturas, perks e influencia quedaron en cero.");
            if (gChapterId != 0)
            {
                format(line, sizeof line, "Capitulo %d de %d: %s", gChapterOrder, gChapterTotal, gChapterTitle);
                Season_MsgAll(line);
            }
            format(line, sizeof line, "~y~temporada~n~~w~%s", gSeasonName);
            GameTextForAll(line, 5000, 1);

            CallLocalFunction("OnSeasonStateChanged", "ii", gSeasonId, 1);

            if (gChapterId != 0)
            {
                format(code, sizeof code, "cap%d_intro", gChapterOrder);
                Season_QueueCinematic(gSeasonId, code);
            }
        }
        case SEASON_LOAD_RELOAD:
        {
            if (!wasActive || oldSeasonId != gSeasonId)
            {
                Season_ClearPlayers();
                Season_LoadConnectedPlayers();
            }
        }
        case SEASON_LOAD_CHAPTER:
        {
            CallLocalFunction("OnSeasonChapterChanged", "ii", extra, gChapterId);

            format(line, sizeof line, "Nuevo capitulo (%d de %d): %s", gChapterOrder, gChapterTotal, gChapterTitle);
            Season_MsgAll(line);
            format(line, sizeof line, "~y~capitulo %d~n~~w~%s", gChapterOrder, gChapterTitle);
            GameTextForAll(line, 5000, 1);

            format(code, sizeof code, "cap%d_intro", gChapterOrder);
            Season_QueueCinematic(gSeasonId, code);
        }
        default:
        {
            Season_LoadConnectedPlayers();
        }
    }
    return 1;
}

stock Season_Activate(seasonid, firstchapterid, const branch[])
{
    Preseason_Finish();

    new query[256];
    mysql_format(Connection, query, sizeof query,
        "UPDATE `seasons` SET `status` = 'active', `activated_at` = NOW() WHERE `id` = %d AND `status` = 'draft'",
        seasonid);
    mysql_tquery(Connection, query, "", "");

    if (firstchapterid != 0)
    {
        mysql_format(Connection, query, sizeof query,
            "UPDATE `season_chapters` SET `status` = 'active', `active_branch` = NULLIF('%e', '') WHERE `id` = %d",
            branch, firstchapterid);
        mysql_tquery(Connection, query, "", "");
    }

    Season_LoadActive(SEASON_LOAD_ACTIVATED, 0);
    return 1;
}

stock Season_Finish()
{
    if (!gSeasonActive)
        return 0;

    new seasonid = gSeasonId;
    Season_SnapshotStats("season", seasonid);

    new query[256];
    mysql_format(Connection, query, sizeof query,
        "UPDATE `seasons` SET `status` = 'finished', `finished_at` = NOW() WHERE `id` = %d", seasonid);
    mysql_tquery(Connection, query, "", "");

    mysql_format(Connection, query, sizeof query,
        "UPDATE `season_chapters` SET `status` = 'resolved', `resolved_at` = IFNULL(`resolved_at`, NOW()) \
         WHERE `season_id` = %d AND `status` = 'active'", seasonid);
    mysql_tquery(Connection, query, "", "");

    new line[144];
    format(line, sizeof line, "La temporada \"%s\" termino. Gracias por participar.", gSeasonName);

    Season_StopRuntime();
    Season_ClearPlayers();
    Season_ClearState();

    Season_MsgAll(line);
    Season_MsgAll("Los documentos de la temporada quedan en el archivo publico de /odi.");
    CallLocalFunction("OnSeasonStateChanged", "ii", seasonid, 0);
    return 1;
}

// Closes the current chapter and activates the branch of the next one that matches the outcome
// (or the default branch). Without a next chapter the season finishes.
stock Season_ResolveChapter(winnerclanid, const outcome[])
{
    if (!gSeasonActive || gChapterId == 0)
        return 0;

    new query[768];
    mysql_format(Connection, query, sizeof query,
        "UPDATE `season_chapters` SET `status` = 'resolved', `winner_clan_id` = %d, `outcome` = '%e', \
         `resolved_at` = NOW() WHERE `id` = %d",
        winnerclanid, outcome, gChapterId);
    mysql_tquery(Connection, query, "", "");

    mysql_format(Connection, query, sizeof query,
        "SELECT c.`id`, IFNULL(\
            (SELECT b.`code` FROM `season_branches` b WHERE b.`chapter_id` = c.`id` AND b.`required_outcome` = '%e' ORDER BY b.`id` LIMIT 1), \
            IFNULL((SELECT b.`code` FROM `season_branches` b WHERE b.`chapter_id` = c.`id` AND b.`required_outcome` IS NULL ORDER BY b.`id` LIMIT 1), '')\
         ) AS `branch` \
         FROM `season_chapters` c WHERE c.`season_id` = %d AND c.`sort_order` > %d \
         ORDER BY c.`sort_order` ASC LIMIT 1",
        outcome, gSeasonId, gChapterOrder);
    mysql_tquery(Connection, query, "Season_OnNextChapter", "iiis", gSeasonId, gChapterId, gChapterOrder, outcome);
    return 1;
}

public Season_OnNextChapter(seasonid, oldchapterid, oldorder, const outcome[])
{
    if (!gSeasonActive || seasonid != gSeasonId)
        return 1;

    new code[48];
    format(code, sizeof code, "cap%d_%s", oldorder, outcome);
    Season_QueueCinematic(seasonid, code);

    if (!cache_num_rows())
    {
        Season_Finish();
        return 1;
    }

    new nextid, branch[32];
    cache_get_value_name_int(0, "id", nextid);
    cache_get_value_name(0, "branch", branch, sizeof branch);

    new query[256];
    mysql_format(Connection, query, sizeof query,
        "UPDATE `season_chapters` SET `status` = 'active', `active_branch` = NULLIF('%e', '') WHERE `id` = %d",
        branch, nextid);
    mysql_tquery(Connection, query, "", "");

    Season_LoadActive(SEASON_LOAD_CHAPTER, oldchapterid);
    return 1;
}
