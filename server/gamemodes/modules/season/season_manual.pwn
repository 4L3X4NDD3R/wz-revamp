// Mini and canonical events have no map type. Staff opens a score window and
// the server records clan kills, zone captures and extra points until it closes.
// The hourly fights (signal, truck, hvt) do not use this file.

forward Manual_OnInserted();

#define MANUAL_MAX_CLANS                (16)

new bool:gManualOpen = false;
new gManualKind = EV_KIND_MINI;
new gManualDbId = 0;
new gManualName[48];
new gManualClan[MANUAL_MAX_CLANS];
new gManualKills[MANUAL_MAX_CLANS];
new gManualCaptures[MANUAL_MAX_CLANS];
new gManualExtra[MANUAL_MAX_CLANS];
new gManualCount = 0;

stock Manual_ResetMemory()
{
    gManualOpen = false;
    gManualKind = EV_KIND_MINI;
    gManualDbId = 0;
    gManualName[0] = EOS;
    gManualCount = 0;
    return 1;
}

stock Manual_Points(slot)
{
    return gManualKills[slot] + gManualCaptures[slot] + gManualExtra[slot];
}

stock Manual_Slot(clanid, bool:create)
{
    if (clanid <= 0)
        return -1;

    for (new i = 0; i < gManualCount; i++)
    {
        if (gManualClan[i] == clanid)
            return i;
    }
    if (!create)
        return -1;
    if (gManualCount >= MANUAL_MAX_CLANS)
    {
        printf("[manual] score table full, clan %d ignored", clanid);
        return -1;
    }

    new slot = gManualCount++;
    gManualClan[slot] = clanid;
    gManualKills[slot] = 0;
    gManualCaptures[slot] = 0;
    gManualExtra[slot] = 0;
    return slot;
}

stock Manual_SaveSlot(slot)
{
    if (gManualDbId <= 0 || slot < 0 || slot >= gManualCount)
        return 0;

    new query[256];
    mysql_format(Connection, query, sizeof query,
        "INSERT INTO `season_manual_scores` (`event_id`, `clan_id`, `kills`, `captures`, `extra`) \
         VALUES (%d, %d, %d, %d, %d) \
         ON DUPLICATE KEY UPDATE `kills` = VALUES(`kills`), `captures` = VALUES(`captures`), `extra` = VALUES(`extra`)",
        gManualDbId, gManualClan[slot], gManualKills[slot], gManualCaptures[slot], gManualExtra[slot]);
    mysql_tquery(Connection, query, "", "");
    return 1;
}

stock Manual_NoteKill(killerid, victimid)
{
    if (!gManualOpen || !gSeasonActive)
        return 0;
    if (!Season_IsLogged(killerid) || !Season_IsLogged(victimid))
        return 0;

    new clanid = Season_ClanId(killerid);
    if (clanid <= 0 || clanid == Season_ClanId(victimid))
        return 0;

    new slot = Manual_Slot(clanid, true);
    if (slot == -1)
        return 0;

    gManualKills[slot]++;
    Manual_SaveSlot(slot);
    return 1;
}

stock Manual_NoteCapture(playerid)
{
    if (!gManualOpen || !gSeasonActive)
        return 0;
    if (!Season_IsLogged(playerid))
        return 0;

    new clanid = Season_ClanId(playerid);
    if (clanid <= 0)
        return 0;

    new slot = Manual_Slot(clanid, true);
    if (slot == -1)
        return 0;

    gManualCaptures[slot]++;
    Manual_SaveSlot(slot);
    return 1;
}

stock Manual_Open(playerid, kind, const name[])
{
    if (gManualOpen)
        return Season_Error(playerid, "Ya hay un registro abierto. Cerralo o cancelalo con /tregistro.");
    if (name[0] == EOS)
        return Season_Error(playerid, "El registro necesita un nombre.");

    gManualOpen = true;
    gManualKind = kind;
    gManualDbId = 0;
    gManualCount = 0;
    strcopy(gManualName, name, sizeof gManualName);

    new kindCode[8], query[256];
    if (kind == EV_KIND_CANON)
        strcopy(kindCode, "canon", sizeof kindCode);
    else
        strcopy(kindCode, "mini", sizeof kindCode);
    mysql_format(Connection, query, sizeof query,
        "INSERT INTO `season_manual_events` (`season_id`, `chapter_id`, `kind`, `name`) \
         VALUES (%d, %d, '%e', '%e')",
        gSeasonId, gChapterId, kindCode, name);
    mysql_tquery(Connection, query, "Manual_OnInserted", "");

    new line[144];
    if (kind == EV_KIND_CANON)
    {
        CallLocalFunction("OnSeasonCanonRunning", "i", 1);
        format(line, sizeof line, "EVENTO CANONICO \"%s\". Kills y capturas de cada clan quedan anotadas.", name);
    }
    else
        format(line, sizeof line, "Registro \"%s\" abierto. Kills y capturas cuentan. El clan ganador recibe un expediente de la ODI.", name);
    Season_MsgAll(line);
    printf("[manual] opened %s kind %d", name, kind);
    return 1;
}

public Manual_OnInserted()
{
    new id = cache_insert_id();
    if (!gManualOpen)
    {
        if (id > 0)
        {
            new query[160];
            mysql_format(Connection, query, sizeof query,
                "UPDATE `season_manual_events` SET `status` = 'cancelled', `ended_at` = NOW() WHERE `id` = %d", id);
            mysql_tquery(Connection, query, "", "");
        }
        return 1;
    }

    gManualDbId = id;
    for (new i = 0; i < gManualCount; i++)
        Manual_SaveSlot(i);
    return 1;
}

stock Manual_Show(playerid)
{
    if (!gManualOpen)
        return Season_Error(playerid, "No hay un registro abierto.");

    new line[144], label[12];
    if (gManualKind == EV_KIND_CANON)
        strcopy(label, "Canonico", sizeof label);
    else
        strcopy(label, "Mini", sizeof label);
    format(line, sizeof line, "%s \"%s\". /tregistro sumar anota puntos aparte.", label, gManualName);
    Season_Msg(playerid, line);

    if (gManualCount == 0)
        return Season_Msg(playerid, "Nadie sumo puntos todavia.");

    new order[MANUAL_MAX_CLANS];
    for (new i = 0; i < gManualCount; i++)
        order[i] = i;
    for (new i = 0; i < gManualCount; i++)
    {
        for (new j = i + 1; j < gManualCount; j++)
        {
            if (Manual_Points(order[j]) > Manual_Points(order[i]))
            {
                new tmp = order[i];
                order[i] = order[j];
                order[j] = tmp;
            }
        }
    }

    for (new n = 0; n < gManualCount; n++)
    {
        new slot = order[n];
        new tag[16];
        Event_ClanTagById(gManualClan[slot], tag, sizeof tag);
        format(line, sizeof line, "%d. [%s] %d pts (kills %d, capturas %d, extra %d)",
            n + 1, tag, Manual_Points(slot), gManualKills[slot], gManualCaptures[slot], gManualExtra[slot]);
        Season_Msg(playerid, line);
    }
    return 1;
}

stock Manual_Add(playerid, clanid, points)
{
    if (!gManualOpen)
        return Season_Error(playerid, "No hay un registro abierto.");

    new slot = Manual_Slot(clanid, true);
    if (slot == -1)
        return Season_Error(playerid, "No entra otro clan en el registro.");

    gManualExtra[slot] += points;
    Manual_SaveSlot(slot);

    new tag[16], line[128];
    Event_ClanTagById(clanid, tag, sizeof tag);
    if (points > 0)
        format(line, sizeof line, "[%s] +%d. Total %d.", tag, points, Manual_Points(slot));
    else
        format(line, sizeof line, "[%s] %d. Total %d.", tag, points, Manual_Points(slot));
    Season_Msg(playerid, line);
    printf("[manual] clan %d extra %d", clanid, points);
    return 1;
}

stock Manual_Pay(clanid)
{
    new money, activity[16];
    if (gManualKind == EV_KIND_CANON)
    {
        money = EV_MONEY_CANON;
        strcopy(activity, "manual_canon", sizeof activity);
    }
    else
    {
        money = EV_MONEY_MINI;
        strcopy(activity, "manual_mini", sizeof activity);
    }

    Season_GrantClan(clanid, activity, EV_CLAN_INFLUENCE, gManualName);

    new line[128];
    foreach (new i : Player)
    {
        if (!Season_IsLogged(i) || Season_ClanId(i) != clanid)
            continue;
        new got = Season_Grant(i, activity, EV_PARTICIPANT_INFLUENCE, gManualName);
        Season_GiveMoney(i, money);
        if (got > 0)
            format(line, sizeof line, "+%d influencia personal y +$%d por el registro.", got, money);
        else
            format(line, sizeof line, "+$%d por el registro.", money);
        Season_Msg(i, line);
        CallLocalFunction("OnSeasonEventReward", "ii", i, gManualKind);
    }
    return 1;
}

stock Manual_Finish(const status[], winner, const outcome[])
{
    new bool:wasCanon = gManualKind == EV_KIND_CANON;
    new id = gManualDbId;
    new query[320];

    if (id > 0)
    {
        mysql_format(Connection, query, sizeof query,
            "UPDATE `season_manual_events` SET `status` = '%e', `winner_clan` = NULLIF(%d, 0), \
             `outcome_hint` = NULLIF('%e', ''), `ended_at` = NOW() WHERE `id` = %d AND `status` = 'running'",
            status, winner, outcome, id);
        mysql_tquery(Connection, query, "", "");
        for (new i = 0; i < gManualCount; i++)
            Manual_SaveSlot(i);
    }

    if (wasCanon)
        CallLocalFunction("OnSeasonCanonRunning", "i", 0);

    Manual_ResetMemory();
    return 1;
}

// forceClan 0 picks the unique leader. A tie or an empty board stays open.
stock Manual_Close(playerid, forceClan, const outcome[])
{
    if (!gManualOpen)
        return Season_Error(playerid, "No hay un registro abierto.");
    if (gManualDbId <= 0)
        return Season_Error(playerid, "El registro todavia se esta guardando. Proba de nuevo.");

    new winner = forceClan;
    if (winner <= 0)
    {
        new bestSlot = -1, bestPoints = 0, ties = 0;
        for (new i = 0; i < gManualCount; i++)
        {
            new points = Manual_Points(i);
            if (points <= 0)
                continue;
            if (points > bestPoints)
            {
                bestPoints = points;
                bestSlot = i;
                ties = 1;
            }
            else if (points == bestPoints)
                ties++;
        }
        if (bestSlot == -1)
            return Season_Error(playerid, "Nadie sumo puntos. Cerra con /tregistro cerrar <clanid>.");
        if (ties != 1)
            return Season_Error(playerid, "Hay empate. Cerra con /tregistro cerrar <clanid> o suma un punto.");
        winner = gManualClan[bestSlot];
    }
    else if (Manual_Slot(winner, true) == -1)
        return Season_Error(playerid, "No entra otro clan en el registro.");

    new tag[16], line[176], kind = gManualKind, name[48];
    strcopy(name, gManualName, sizeof name);
    Event_ClanTagById(winner, tag, sizeof tag);
    format(line, sizeof line, "[%s] gano el registro \"%s\".", tag, name);
    Season_MsgAll(line);

    Manual_Pay(winner);
    if (kind == EV_KIND_MINI)
        Event_GrantPoolIntel(winner, "intel");
    Manual_Finish("won", winner, outcome);

    if (kind == EV_KIND_CANON)
    {
        CallLocalFunction("OnSeasonCanonWon", "i", winner);
        new hint[24];
        if (outcome[0] != EOS)
            strcopy(hint, outcome, sizeof hint);
        else
            strcopy(hint, "<resultado>", sizeof hint);
        format(line, sizeof line, "Evento canonico ganado por [%s]. Sugerencia: /tresolver %d %s", tag, winner, hint);
        foreach (new i : Player)
        {
            if (Season_IsLogged(i) && Season_HasStaffLevel(i, 3))
                Season_Msg(i, line);
        }
    }

    printf("[manual] closed %s winner %d", name, winner);
    return 1;
}

stock Manual_Cancel(playerid)
{
    if (!gManualOpen)
        return Season_Error(playerid, "No hay un registro abierto.");

    new line[144];
    format(line, sizeof line, "Se cancelo el registro \"%s\". No hay ganador.", gManualName);
    Season_MsgAll(line);
    printf("[manual] cancelled %s", gManualName);

    if (gManualDbId <= 0)
    {
        new bool:wasCanon = gManualKind == EV_KIND_CANON;
        Manual_ResetMemory();
        if (wasCanon)
            CallLocalFunction("OnSeasonCanonRunning", "i", 0);
        return 1;
    }

    Manual_Finish("cancelled", 0, "");
    return 1;
}

stock Manual_Shutdown()
{
    if (!gManualOpen)
        return 0;

    printf("[manual] shutdown %s", gManualName);
    if (gManualDbId <= 0)
    {
        new bool:wasCanon = gManualKind == EV_KIND_CANON;
        Manual_ResetMemory();
        if (wasCanon)
            CallLocalFunction("OnSeasonCanonRunning", "i", 0);
        return 1;
    }

    Manual_Finish("cancelled", 0, "");
    return 1;
}
