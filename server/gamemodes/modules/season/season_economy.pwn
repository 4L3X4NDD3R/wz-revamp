// Influence is the only season currency. Each player earns personal influence and the clan
// adds up what its members earn. Every reward goes through Season_Grant / Season_GrantClan
// so the multiplier and the activity log always apply.
// Presence is batched: one multi-row upsert per table per tick, never one query per player.

forward Season_PresenceTick();

new gSeasonPresenceTimer = -1;

stock Season_StartRuntime()
{
    if (gSeasonPresenceTimer == -1)
        gSeasonPresenceTimer = SetTimer("Season_PresenceTick", SEASON_PRESENCE_TICK_MS, true);
    Event_StartScheduler();
    return 1;
}

// Freezes the current users counters into season_stat_snapshots. Connected players are saved first;
// every query runs on the same connection, so the copy sees their latest values.
stock Season_SnapshotStats(const kind[], seasonid)
{
    foreach (new i : Player)
    {
        if (Player[i][Logged] && Player[i][ID] > 0)
            SaveAccount(i, false);
    }

    new query[640];
    mysql_format(Connection, query, sizeof query,
        "DELETE FROM `season_stat_snapshots` WHERE `kind` = '%e' AND `season_id` = %d", kind, seasonid);
    mysql_tquery(Connection, query, "", "");

    mysql_format(Connection, query, sizeof query,
        "INSERT INTO `season_stat_snapshots` \
         (`kind`, `season_id`, `user_id`, `name`, `clan_id`, `kills`, `deaths`, `score`, `captures`, `money`, `playtime`) \
         SELECT '%e', %d, `id`, `name`, `clan_id`, `kills`, `deaths`, `score`, `captures`, `money`, `playtime` FROM `users` \
         WHERE `kills` > 0 OR `deaths` > 0 OR `score` > 0 OR `captures` > 0 OR `money` > 0",
        kind, seasonid);
    mysql_tquery(Connection, query, "", "");
    printf("[season] stats snapshot %s %d", kind, seasonid);
    return 1;
}

// Called only when staff activates a season. Boot and /trecargar must not wipe progress.
stock Season_ResetEconomy(seasonid)
{
    if (seasonid <= 0)
        return 0;

    Season_SnapshotStats("preseason", seasonid);

    foreach (new i : Player)
    {
        if (!IsPlayerConnected(i) || !Player[i][Logged])
            continue;

        ResetPlayerMoney(i);
        Player[i][Money] = 0;
        SetPlayerScore(i, 0);
        Player[i][Score] = 0;
        Player[i][Kills] = 0;
        Player[i][Deaths] = 0;
        Player[i][Captures] = 0;
        CallingCards_OnMoneyChanged(i);
        SeasonPlayerInfluence[i] = 0;
        SeasonPassiveToday[i] = 0;
        SeasonPassiveDay[i] = 0;
        SeasonPlayerPresence[i] = 0;
    }

    // The `kills` log is kept: weapon calling cards count lifetime kills from it.
    mysql_tquery(Connection,
        "UPDATE `users` SET `money` = 0, `score` = 0, `kills` = 0, `deaths` = 0, `captures` = 0", "", "");

    new query[320];
    mysql_format(Connection, query, sizeof query,
        "DELETE FROM `season_player_stats` WHERE `season_id` = %d", seasonid);
    mysql_tquery(Connection, query, "", "");

    mysql_format(Connection, query, sizeof query,
        "DELETE FROM `season_clan_stats` WHERE `chapter_id` IN \
         (SELECT `id` FROM `season_chapters` WHERE `season_id` = %d)", seasonid);
    mysql_tquery(Connection, query, "", "");

    mysql_format(Connection, query, sizeof query,
        "DELETE FROM `season_activity_log` WHERE `chapter_id` IN \
         (SELECT `id` FROM `season_chapters` WHERE `season_id` = %d)", seasonid);
    mysql_tquery(Connection, query, "", "");

    LoadTopsFromDB();
    CefPerks_RefreshAll();
    printf("[season] money, combat stats and influence reset for season %d", seasonid);
    return 1;
}

stock Season_StopRuntime()
{
    if (gSeasonPresenceTimer != -1)
    {
        KillTimer(gSeasonPresenceTimer);
        gSeasonPresenceTimer = -1;
    }
    Event_StopScheduler();
    Event_Shutdown();
    Manual_Shutdown();
    return 1;
}

stock Season_ApplyMult(amount)
{
    if (amount <= 0)
        return 0;
    return floatround(float(amount) * gSeasonMult, floatround_round);
}

stock Season_Today()
{
    new year, month, day;
    getdate(year, month, day);
    return year * 10000 + month * 100 + day;
}

stock Season_DayString(today, dest[], len = sizeof dest)
{
    return format(dest, len, "%04d-%02d-%02d", today / 10000, (today / 100) % 100, today % 100);
}

// Passive gain for one more online minute, with diminishing returns past the daily soft cap.
stock Season_PassiveGain(playerid, today)
{
    if (SeasonPassiveDay[playerid] != today)
    {
        SeasonPassiveDay[playerid] = today;
        SeasonPassiveToday[playerid] = 0;
    }
    SeasonPassiveToday[playerid]++;

    new minutes = SeasonPassiveToday[playerid];
    if (minutes <= SEASON_PASSIVE_SOFT_CAP)
        return Season_ApplyMult(SEASON_INFLUENCE_PER_MINUTE);
    if ((minutes - SEASON_PASSIVE_SOFT_CAP) % SEASON_PASSIVE_SLOW_EVERY == 0)
        return Season_ApplyMult(SEASON_INFLUENCE_PER_MINUTE);
    return 0;
}

public Season_PresenceTick()
{
    if (!gSeasonActive)
        return 1;

    static playerSql[MAX_PLAYERS * 64 + 320];
    static clanSql[MAX_PLAYERS * 40 + 320];
    new clanIds[MAX_PLAYERS], clanMembers[MAX_PLAYERS], clanGain[MAX_PLAYERS], clanCount = 0;
    new rows = 0, row[96], day[12];
    new today = Season_Today();
    Season_DayString(today, day);

    playerSql[0] = EOS;
    foreach (new i : Player)
    {
        if (!Season_IsLogged(i) || !SeasonPlayerLoaded[i] || Season_IsAfk(i))
            continue;

        new clanid = Season_ClanId(i);
        new gain = Season_PassiveGain(i, today);
        SeasonPlayerInfluence[i] += gain;
        SeasonPlayerPresence[i]++;

        if (rows > 0)
            strcat(playerSql, ",");
        format(row, sizeof row, "(%d,%d,%d,1,%d,%d,'%s',NOW())",
            gSeasonId, Season_AccountId(i), clanid, gain, SeasonPassiveToday[i], day);
        strcat(playerSql, row);
        rows++;

        if (clanid == 0)
            continue;

        new slot = -1;
        for (new c = 0; c < clanCount; c++)
        {
            if (clanIds[c] == clanid)
            {
                slot = c;
                break;
            }
        }
        if (slot == -1)
        {
            slot = clanCount++;
            clanIds[slot] = clanid;
            clanMembers[slot] = 0;
            clanGain[slot] = 0;
        }
        clanMembers[slot]++;
        clanGain[slot] += gain;
    }

    if (rows == 0)
        return 1;

    static query[MAX_PLAYERS * 64 + 640];
    strcopy(query, "INSERT INTO `season_player_stats` (`season_id`, `user_id`, `clan_id`, `presence_minutes`, \
        `influence`, `passive_today`, `passive_day`, `last_seen`) VALUES ");
    strcat(query, playerSql);
    strcat(query, " ON DUPLICATE KEY UPDATE `presence_minutes` = `presence_minutes` + VALUES(`presence_minutes`), \
         `influence` = `influence` + VALUES(`influence`), `passive_today` = VALUES(`passive_today`), \
         `passive_day` = VALUES(`passive_day`), `clan_id` = VALUES(`clan_id`), `last_seen` = VALUES(`last_seen`)");
    mysql_tquery(Connection, query, "", "");

    if (clanCount == 0 || gChapterId == 0)
        return 1;

    clanSql[0] = EOS;
    for (new c = 0; c < clanCount; c++)
    {
        if (c > 0)
            strcat(clanSql, ",");
        format(row, sizeof row, "(%d,%d,%d,%d)", gChapterId, clanIds[c], clanGain[c], clanMembers[c]);
        strcat(clanSql, row);
    }

    strcopy(query, "INSERT INTO `season_clan_stats` (`chapter_id`, `clan_id`, `influence`, `presence_minutes`) VALUES ");
    strcat(query, clanSql);
    strcat(query, " ON DUPLICATE KEY UPDATE `influence` = `influence` + VALUES(`influence`), \
         `presence_minutes` = `presence_minutes` + VALUES(`presence_minutes`)");
    mysql_tquery(Connection, query, "", "");
    return 1;
}

// Personal reward: adds to the player and to their clan. Returns the influence granted.
stock Season_Grant(playerid, const activity[], influence, const detail[] = "")
{
    if (!gSeasonActive || gChapterId == 0 || !Season_IsLogged(playerid) || !SeasonPlayerLoaded[playerid])
        return 0;

    influence = Season_ApplyMult(influence);
    if (influence <= 0)
        return 0;

    new accountid = Season_AccountId(playerid);
    new clanid = Season_ClanId(playerid);
    new query[400];

    SeasonPlayerInfluence[playerid] += influence;
    mysql_format(Connection, query, sizeof query,
        "UPDATE `season_player_stats` SET `influence` = `influence` + %d WHERE `season_id` = %d AND `user_id` = %d",
        influence, gSeasonId, accountid);
    mysql_tquery(Connection, query, "", "");

    if (clanid > 0)
    {
        mysql_format(Connection, query, sizeof query,
            "INSERT INTO `season_clan_stats` (`chapter_id`, `clan_id`, `influence`) VALUES (%d, %d, %d) \
             ON DUPLICATE KEY UPDATE `influence` = `influence` + VALUES(`influence`)",
            gChapterId, clanid, influence);
        mysql_tquery(Connection, query, "", "");
    }

    mysql_format(Connection, query, sizeof query,
        "INSERT INTO `season_activity_log` (`chapter_id`, `user_id`, `clan_id`, `activity`, `influence`, `detail`) \
         VALUES (%d, %d, %d, '%e', %d, '%e')",
        gChapterId, accountid, clanid, activity, influence, detail);
    mysql_tquery(Connection, query, "", "");
    return influence;
}

// Clan-only reward (no player behind it). Logged with user_id 0.
stock Season_GrantClan(clanid, const activity[], influence, const detail[] = "")
{
    if (!gSeasonActive || gChapterId == 0 || clanid <= 0)
        return 0;

    influence = Season_ApplyMult(influence);
    if (influence <= 0)
        return 0;

    new query[400];
    mysql_format(Connection, query, sizeof query,
        "INSERT INTO `season_clan_stats` (`chapter_id`, `clan_id`, `influence`) VALUES (%d, %d, %d) \
         ON DUPLICATE KEY UPDATE `influence` = `influence` + VALUES(`influence`)",
        gChapterId, clanid, influence);
    mysql_tquery(Connection, query, "", "");

    mysql_format(Connection, query, sizeof query,
        "INSERT INTO `season_activity_log` (`chapter_id`, `user_id`, `clan_id`, `activity`, `influence`, `detail`) \
         VALUES (%d, 0, %d, '%e', %d, '%e')",
        gChapterId, clanid, activity, influence, detail);
    mysql_tquery(Connection, query, "", "");
    return influence;
}
