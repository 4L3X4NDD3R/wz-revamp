#include <pp-hooks>
#include <progress2>

// Hourly events only. signal, truck and hvt. Mini and canonical events are a
// separate score window (season_manual.pwn), not a mode of these fights.
// Type logic lives in season_event_signal/truck/hvt.pwn; this file owns state, rewards and announcements.

forward Event_SchedulerTick();
forward Event_Tick();
forward Event_OnSpot(serial, kind, rewardDoc, rewardFrag, const outcome[], staffid);
forward Event_OnPoolIntel(clanid);
forward Event_OnRewardDoc(clanid, docid, fragorder);

new const EvTypeCodes[][] = {"", "signal", "truck", "hvt"};
new const EvKindCodes[][] = {"hourly", "mini", "canon"};

new gEvSchedulerTimer = -1;
new gEvTickTimer = -1;
new bool:gEvAuto = true;
new bool:gEvStarting = false;
new gEvLastHourKey = -1;
new gEvLastAnnounceKey = -1;

new gEvType = EV_TYPE_NONE;
new gEvKind = EV_KIND_HOURLY;
new gEvSerial = 0;
new gEvSpotId = 0;
new gEvSpotName[48];
new Float:gEvX, Float:gEvY, Float:gEvZ, Float:gEvA;
new Float:gEvDestX, Float:gEvDestY, Float:gEvDestZ;
new gEvEndsAt = 0;
new gEvOutcome[24];
new gEvGangZone = -1;

new gEvClanIds[EV_MAX_CLANS];
new gEvClanSecs[EV_MAX_CLANS];
new gEvClanCount = 0;
new gEvHolderClan = 0;

new bool:gEvParticipant[MAX_PLAYERS];
new EvBar[MAX_PLAYERS] = {INVALID_PLAYER_BAR_ID, ...};

stock bool:Event_IsRunning()
{
    return gEvType != EV_TYPE_NONE;
}

/* ------------------------------------------------------------------ */
/*  Scheduler                                                          */
/* ------------------------------------------------------------------ */

stock Event_StartScheduler()
{
    if (gEvSchedulerTimer == -1)
        gEvSchedulerTimer = SetTimer("Event_SchedulerTick", EV_SCHEDULER_MS, true);
    return 1;
}

stock Event_StopScheduler()
{
    if (gEvSchedulerTimer != -1)
    {
        KillTimer(gEvSchedulerTimer);
        gEvSchedulerTimer = -1;
    }
    return 1;
}

public Event_SchedulerTick()
{
    if (!gSeasonActive || !gEvAuto)
        return 1;

    new year, month, day, hour, minute, second;
    getdate(year, month, day);
    gettime(hour, minute, second);
    new key = ((month * 31) + day) * 24 + hour;

    if (minute == EV_ANNOUNCE_MINUTE && gEvLastAnnounceKey != key && !Event_IsRunning() && !CallLocalFunction("Story_IsRunning", ""))
    {
        gEvLastAnnounceKey = key;
        Season_MsgAll("Un evento de temporada comienza en 2 minutos.");
        Event_EmitOdiAll("", "EVENTO EN 2 MINUTOS", "announce", 120, "");
    }

    if (minute < 2 && gEvLastHourKey != key)
    {
        gEvLastHourKey = key;
        if (!Event_IsRunning() && !gEvStarting && !CallLocalFunction("Story_IsRunning", ""))
            Event_Request(random(3) + 1, 0, EV_KIND_HOURLY, 0, 0, "", INVALID_PLAYER_ID, false);
    }
    return 1;
}

/* ------------------------------------------------------------------ */
/*  Start                                                              */
/* ------------------------------------------------------------------ */

// strictType: only spots of that type (staff). Otherwise the type is a preference (hourly).
stock Event_Request(type, spotid, kind, rewardDoc, rewardFrag, const outcome[], staffid, bool:strictType)
{
    if (!gSeasonActive || Event_IsRunning() || gEvStarting || CallLocalFunction("Story_IsRunning", ""))
        return 0;

    gEvStarting = true;
    gEvSerial++;

    new query[900], filter[160];
    if (spotid > 0)
        format(filter, sizeof filter, "`id` = %d", spotid);
    else
        format(filter, sizeof filter, "`boundary_id` = %d", GetActiveBoundaryID());
    if (strictType)
    {
        new extra[48];
        format(extra, sizeof extra, " AND `type` + 0 = %d", type);
        strcat(filter, extra);
    }

    mysql_format(Connection, query, sizeof query,
        "SELECT `id`, `type` + 0 AS `tnum`, `name`, `x`, `y`, `z`, `a`, \
         IFNULL(`dest_x`, 0) AS `dx`, IFNULL(`dest_y`, 0) AS `dy`, IFNULL(`dest_z`, 0) AS `dz`, \
         (`dest_x` IS NOT NULL) AS `has_dest` \
         FROM `season_event_spots` WHERE `enabled` = 1 AND %s \
         AND (`type` <> 'truck' OR `dest_x` IS NOT NULL) \
         ORDER BY (`type` + 0 = %d) DESC, RAND() LIMIT 1",
        filter, type);
    mysql_tquery(Connection, query, "Event_OnSpot", "iiiisi", gEvSerial, kind, rewardDoc, rewardFrag, outcome, staffid);
    return 1;
}

public Event_OnSpot(serial, kind, rewardDoc, rewardFrag, const outcome[], staffid)
{
    if (serial != gEvSerial)
        return 1;
    gEvStarting = false;

    if (!gSeasonActive || Event_IsRunning())
        return 1;

    if (!cache_num_rows())
    {
        if (staffid != INVALID_PLAYER_ID && IsPlayerConnected(staffid))
            Season_Error(staffid, "No hay un lugar valido para ese evento en el condado activo (/teventos).");
        else
            printf("[event] no spot for boundary %d", GetActiveBoundaryID());
        return 1;
    }

    new type;
    cache_get_value_name_int(0, "id", gEvSpotId);
    cache_get_value_name_int(0, "tnum", type);
    cache_get_value_name(0, "name", gEvSpotName, sizeof gEvSpotName);
    cache_get_value_name_float(0, "x", gEvX);
    cache_get_value_name_float(0, "y", gEvY);
    cache_get_value_name_float(0, "z", gEvZ);
    cache_get_value_name_float(0, "a", gEvA);
    cache_get_value_name_float(0, "dx", gEvDestX);
    cache_get_value_name_float(0, "dy", gEvDestY);
    cache_get_value_name_float(0, "dz", gEvDestZ);

    Event_Begin(type, kind, rewardDoc, rewardFrag, outcome, staffid);
    return 1;
}

stock Event_Begin(type, kind, rewardDoc, rewardFrag, const outcome[], staffid)
{
    gEvType = type;
    gEvKind = kind;
    strcopy(gEvOutcome, outcome, sizeof gEvOutcome);
    gEvEndsAt = gettime() + EV_DURATION_SECS;
    gEvClanCount = 0;
    gEvHolderClan = 0;
    for (new i = 0; i < MAX_PLAYERS; i++)
        gEvParticipant[i] = false;

    new ok = 0;
    switch (type)
    {
        case EV_TYPE_SIGNAL: ok = Signal_Begin();
        case EV_TYPE_TRUCK: ok = Truck_Begin();
        case EV_TYPE_HVT: ok = Hvt_Begin();
    }
    if (!ok)
    {
        Event_Cleanup(false);
        if (staffid != INVALID_PLAYER_ID && IsPlayerConnected(staffid))
            Season_Error(staffid, "No se pudo crear el evento.");
        printf("[event] failed to create type %d at spot %d", type, gEvSpotId);
        return 0;
    }

    new query[512];
    mysql_format(Connection, query, sizeof query,
        "INSERT INTO `season_events` (`season_id`, `chapter_id`, `type`, `kind`, `spot_id`, `reward_doc`, `reward_frag`, `outcome_hint`) \
         VALUES (%d, %d, '%e', '%e', %d, NULLIF(%d, 0), %d, NULLIF('%e', ''))",
        gSeasonId, gChapterId, EvTypeCodes[type], EvKindCodes[kind], gEvSpotId, rewardDoc, rewardFrag, outcome);
    mysql_tquery(Connection, query, "", "");

    if (gEvTickTimer == -1)
        gEvTickTimer = SetTimer("Event_Tick", EV_TICK_MS, true);

    new title[96], line[176];
    Event_Title(title, sizeof title);

    switch (type)
    {
        case EV_TYPE_SIGNAL:
            format(line, sizeof line, "Una antena capto una transmision en %s. Mantene el area con tu clan para decodificarla.", gEvSpotName);
        case EV_TYPE_TRUCK:
            format(line, sizeof line, "Un camion blindado salio desde %s. Llevalo al punto de entrega con tu clan.", gEvSpotName);
        default:
            format(line, sizeof line, "Objetivo de alto valor localizado en %s. Mantene su posicion %d segundos sin rivales.", gEvSpotName, EV_HVT_HOLD_SECS);
    }
    Season_MsgAll(line);

    format(line, sizeof line, "~g~evento de temporada~n~~w~%s", gEvSpotName);
    GameTextForAll(line, 5000, 1);

    Event_EmitOdiAll(EvTypeCodes[type], title, "running", EV_DURATION_SECS, "");
    printf("[event] started %s kind %s spot %d", EvTypeCodes[type], EvKindCodes[kind], gEvSpotId);
    return 1;
}

stock Event_Title(dest[], len)
{
    switch (gEvType)
    {
        case EV_TYPE_SIGNAL: format(dest, len, "SENAL INTERCEPTADA - %s", gEvSpotName);
        case EV_TYPE_TRUCK: format(dest, len, "CONVOY BLINDADO - %s", gEvSpotName);
        case EV_TYPE_HVT: format(dest, len, "OBJETIVO DE ALTO VALOR - %s", gEvSpotName);
        default: dest[0] = EOS;
    }
    return 1;
}

/* ------------------------------------------------------------------ */
/*  Tick and end                                                       */
/* ------------------------------------------------------------------ */

public Event_Tick()
{
    if (!Event_IsRunning())
        return 1;

    if (gettime() >= gEvEndsAt)
    {
        Event_End("expired", "El evento termino sin ganador.");
        return 1;
    }

    switch (gEvType)
    {
        case EV_TYPE_SIGNAL: Signal_Tick();
        case EV_TYPE_TRUCK: Truck_Tick();
        case EV_TYPE_HVT: Hvt_Tick();
    }
    return 1;
}

// Closes the event without a winner (expired, failed or cancelled).
stock Event_End(const status[], const message[] = "")
{
    if (!Event_IsRunning())
        return 0;

    new query[256];
    mysql_format(Connection, query, sizeof query,
        "UPDATE `season_events` SET `status` = '%e', `ended_at` = NOW() WHERE `status` = 'running' AND `season_id` = %d",
        status, gSeasonId);
    mysql_tquery(Connection, query, "", "");

    if (message[0] != EOS)
        Season_MsgAll(message);

    new title[96];
    Event_Title(title, sizeof title);
    Event_EmitOdiAll(EvTypeCodes[gEvType], title, status, 0, "");
    printf("[event] %s %s spot %d", status, EvTypeCodes[gEvType], gEvSpotId);

    Event_Cleanup(false);
    return 1;
}

stock Event_Win(clanid)
{
    if (!Event_IsRunning() || clanid <= 0)
        return 0;

    new tag[16], title[96], line[176], activity[24];
    Event_ClanTagById(clanid, tag, sizeof tag);
    Event_Title(title, sizeof title);
    format(activity, sizeof activity, "event_%s", EvTypeCodes[gEvType]);

    new query[256];
    mysql_format(Connection, query, sizeof query,
        "UPDATE `season_events` SET `status` = 'won', `winner_clan` = %d, `ended_at` = NOW() \
         WHERE `status` = 'running' AND `season_id` = %d",
        clanid, gSeasonId);
    mysql_tquery(Connection, query, "", "");

    format(line, sizeof line, "[%s] gano el evento: %s.", tag, title);
    Season_MsgAll(line);

    Event_GiveRewards(clanid, activity, tag);

    Event_EmitOdiAll(EvTypeCodes[gEvType], title, "won", 0, tag);
    printf("[event] won %s by clan %d", EvTypeCodes[gEvType], clanid);

    Event_Cleanup(true);
    return 1;
}

stock Event_Cleanup(bool:won)
{
    switch (gEvType)
    {
        case EV_TYPE_SIGNAL: Signal_Cleanup();
        case EV_TYPE_TRUCK: Truck_Cleanup();
        case EV_TYPE_HVT: Hvt_Cleanup(won);
    }

    if (gEvGangZone != -1)
    {
        GangZoneDestroy(gEvGangZone);
        gEvGangZone = -1;
    }
    if (gEvTickTimer != -1)
    {
        KillTimer(gEvTickTimer);
        gEvTickTimer = -1;
    }

    foreach (new i : Player)
        Event_HideBar(i);
    for (new i = 0; i < MAX_PLAYERS; i++)
        gEvParticipant[i] = false;

    gEvType = EV_TYPE_NONE;
    gEvSpotId = 0;
    gEvClanCount = 0;
    gEvHolderClan = 0;
    gEvOutcome[0] = EOS;
    return 1;
}

// Called when the season stops; drops pending starts too.
stock Event_Shutdown()
{
    gEvStarting = false;
    gEvSerial++;
    if (Event_IsRunning())
        Event_End("cancelled");
    return 1;
}

/* ------------------------------------------------------------------ */
/*  Rewards                                                            */
/* ------------------------------------------------------------------ */

stock Event_GiveRewards(clanid, const activity[], const tag[])
{
    #pragma unused tag
    Season_GrantClan(clanid, activity, EV_CLAN_INFLUENCE, gEvSpotName);

    new money = EV_MONEY_HOURLY;

    new line[128];
    foreach (new i : Player)
    {
        if (!gEvParticipant[i] || Season_ClanId(i) != clanid)
            continue;
        new got = Season_Grant(i, activity, EV_PARTICIPANT_INFLUENCE, gEvSpotName);
        Season_GiveMoney(i, money);
        if (got > 0)
            format(line, sizeof line, "+%d influencia personal y +$%d por el evento.", got, money);
        else
            format(line, sizeof line, "+$%d por el evento.", money);
        Season_Msg(i, line);
        CallLocalFunction("OnSeasonEventReward", "ii", i, gEvKind);
    }
    return 1;
}

// Next locked fragment (or the whole doc if it has no fragments) of a pool document of the
// active season. Prefers the given category and documents the clan already started.
stock Event_GrantPoolIntel(clanid, const preferCategory[])
{
    new query[1400];
    mysql_format(Connection, query, sizeof query,
        "SELECT d.`id`, d.`code`, \
         (SELECT COUNT(*) FROM `odi_fragments` f WHERE f.`document_id` = d.`id`) AS `frag_total`, \
         IFNULL((SELECT MIN(f.`sort_order`) FROM `odi_fragments` f WHERE f.`document_id` = d.`id` \
            AND NOT EXISTS (SELECT 1 FROM `odi_access` a WHERE a.`clan_id` = %d AND a.`document_id` = d.`id` \
            AND a.`fragment_order` = f.`sort_order`)), -1) AS `next_frag`, \
         (SELECT COUNT(*) FROM `odi_access` a WHERE a.`clan_id` = %d AND a.`document_id` = d.`id`) AS `started` \
         FROM `odi_documents` d \
         WHERE d.`season_id` = %d AND d.`pool` = 1 AND d.`category` <> 'lore' \
         AND (d.`public_at` IS NULL OR d.`public_at` > NOW()) \
         AND NOT EXISTS (SELECT 1 FROM `odi_access` a WHERE a.`clan_id` = %d AND a.`document_id` = d.`id` AND a.`fragment_order` = 0) \
         HAVING (`frag_total` = 0 OR `next_frag` > 0) \
         ORDER BY (d.`category` = '%e') DESC, (`started` > 0) DESC, d.`sort_order` ASC, d.`id` ASC LIMIT 1",
        clanid, clanid, gSeasonId, clanid, preferCategory);
    mysql_tquery(Connection, query, "Event_OnPoolIntel", "i", clanid);
    return 1;
}

public Event_OnPoolIntel(clanid)
{
    if (!cache_num_rows())
    {
        foreach (new i : Player)
        {
            if (Season_IsLogged(i) && Season_ClanId(i) == clanid)
                Odi_Msg(i, "No quedan expedientes disponibles para tu clan en esta temporada.");
        }
        return 1;
    }

    new docid, fragTotal, nextFrag, code[32];
    cache_get_value_name_int(0, "id", docid);
    cache_get_value_name(0, "code", code, sizeof code);
    cache_get_value_name_int(0, "frag_total", fragTotal);
    cache_get_value_name_int(0, "next_frag", nextFrag);

    new fragorder = 0;
    if (fragTotal > 0)
        fragorder = nextFrag;

    Event_InsertAccess(clanid, docid, fragorder);
    Odi_NotifyUnlock(clanid, docid, fragorder, code);
    return 1;
}

stock Event_GrantDoc(clanid, docid, fragorder)
{
    new query[160];
    mysql_format(Connection, query, sizeof query, "SELECT `code` FROM `odi_documents` WHERE `id` = %d LIMIT 1", docid);
    mysql_tquery(Connection, query, "Event_OnRewardDoc", "iii", clanid, docid, fragorder);
    return 1;
}

public Event_OnRewardDoc(clanid, docid, fragorder)
{
    if (!cache_num_rows())
    {
        printf("[event] reward doc %d not found", docid);
        return 1;
    }

    new code[32];
    cache_get_value_name(0, "code", code, sizeof code);
    Event_InsertAccess(clanid, docid, fragorder);
    Odi_NotifyUnlock(clanid, docid, fragorder, code);
    return 1;
}

stock Event_InsertAccess(clanid, docid, fragorder)
{
    new query[224];
    mysql_format(Connection, query, sizeof query,
        "INSERT IGNORE INTO `odi_access` (`clan_id`, `document_id`, `fragment_order`, `source`) VALUES (%d, %d, %d, 'event')",
        clanid, docid, fragorder);
    mysql_tquery(Connection, query, "", "");
    return 1;
}

/* ------------------------------------------------------------------ */
/*  Shared helpers for the type modules                                */
/* ------------------------------------------------------------------ */

stock Event_ClanTagById(clanid, dest[], len)
{
    foreach (new i : Player)
    {
        if (Season_IsLogged(i) && Season_ClanId(i) == clanid)
            return Season_ClanTag(i, dest, len);
    }
    return format(dest, len, "CLAN %d", clanid);
}

stock Event_ClanColorById(clanid)
{
    foreach (new i : Player)
    {
        if (Season_IsLogged(i) && Season_ClanId(i) == clanid)
            return Season_ClanColor(i);
    }
    return 0xFFFFFFFF;
}

stock Event_ShowZone()
{
    gEvGangZone = GangZoneCreate(gEvX - EV_ZONE_HALF_SIZE, gEvY - EV_ZONE_HALF_SIZE,
        gEvX + EV_ZONE_HALF_SIZE, gEvY + EV_ZONE_HALF_SIZE);
    if (gEvGangZone == -1)
        return 0;
    GangZoneShowForAll(gEvGangZone, EV_ZONE_COLOR);
    GangZoneFlashForAll(gEvGangZone, 0xFFFFFF55);
    return 1;
}

stock Event_ClanSlot(clanid)
{
    for (new c = 0; c < gEvClanCount; c++)
    {
        if (gEvClanIds[c] == clanid)
            return c;
    }
    if (gEvClanCount >= EV_MAX_CLANS)
        return -1;
    gEvClanIds[gEvClanCount] = clanid;
    gEvClanSecs[gEvClanCount] = 0;
    return gEvClanCount++;
}

// Hold-the-area logic shared by the antenna and the HVT. Only clan members on foot count.
// A lone clan inside progresses; two or more clans pause it. With accumulate=false the
// hold must be continuous: an empty area or a new holder restarts the count.
// Returns the winning clan id, or 0.
stock Event_HoldTick(Float:radius, holdSecs, bool:accumulate)
{
    new firstClan = 0, bool:contested = false, bool:anyone = false;

    foreach (new i : Player)
    {
        if (!Season_CanJoinEvent(i) || IsPlayerInAnyVehicle(i))
            continue;
        if (!IsPlayerInRangeOfPoint(i, radius, gEvX, gEvY, gEvZ))
            continue;

        new clanid = Season_ClanId(i);
        if (clanid == 0)
            continue;

        anyone = true;
        gEvParticipant[i] = true;
        if (firstClan == 0)
            firstClan = clanid;
        else if (firstClan != clanid)
            contested = true;
    }

    if (!contested && anyone)
    {
        if (!accumulate && firstClan != gEvHolderClan)
            gEvClanCount = 0;
        new slot = Event_ClanSlot(firstClan);
        gEvHolderClan = firstClan;
        if (slot != -1)
            gEvClanSecs[slot]++;
    }
    else if (!anyone && !accumulate)
    {
        gEvClanCount = 0;
        gEvHolderClan = 0;
    }

    new secs = 0;
    if (gEvHolderClan != 0)
    {
        new slot = Event_ClanSlot(gEvHolderClan);
        if (slot != -1)
            secs = gEvClanSecs[slot];
    }

    new color = Event_ClanColorById(gEvHolderClan);
    foreach (new i : Player)
    {
        if (!Season_CanJoinEvent(i) || !IsPlayerInRangeOfPoint(i, radius + 10.0, gEvX, gEvY, gEvZ))
        {
            Event_HideBar(i);
            continue;
        }
        Event_SetBar(i, float(holdSecs), float(secs), color);
        if (contested)
            GameTextForPlayer(i, "~r~zona disputada", 1100, 3);
    }

    if (gEvHolderClan != 0 && secs >= holdSecs)
        return gEvHolderClan;
    return 0;
}

stock Event_SetBar(playerid, Float:maxValue, Float:value, color)
{
    if (EvBar[playerid] == INVALID_PLAYER_BAR_ID)
    {
        EvBar[playerid] = CreatePlayerProgressBar(playerid, 0.0, 436.0, 640.0, 5.0, color, maxValue, BAR_DIRECTION_RIGHT);
        if (EvBar[playerid] == INVALID_PLAYER_BAR_ID)
            return 0;
        SetPlayerProgressBarValue(playerid, EvBar[playerid], value);
        ShowPlayerProgressBar(playerid, EvBar[playerid]);
        return 1;
    }
    SetPlayerProgressBarMaxValue(playerid, EvBar[playerid], maxValue);
    SetPlayerProgressBarValue(playerid, EvBar[playerid], value);
    if (GetPlayerProgressBarColour(playerid, EvBar[playerid]) != color)
        SetPlayerProgressBarColour(playerid, EvBar[playerid], color);
    return 1;
}

stock Event_HideBar(playerid)
{
    if (EvBar[playerid] != INVALID_PLAYER_BAR_ID)
    {
        DestroyPlayerProgressBar(playerid, EvBar[playerid]);
        EvBar[playerid] = INVALID_PLAYER_BAR_ID;
    }
    return 1;
}

/* ------------------------------------------------------------------ */
/*  ODI banner and status                                              */
/* ------------------------------------------------------------------ */

stock Event_EmitOdi(playerid, const type[], const title[], const status[], remaining, const detail[])
{
    if (!Odi_IsOpen(playerid) || !Cef_IsBrowserLive(playerid))
        return 0;
    new remainingStr[12];
    format(remainingStr, sizeof remainingStr, "%d", remaining);
    CEF_EmitEvent(playerid, BROWSER_UI, "odi:event",
        CEF_STR(type), CEF_STR(title), CEF_STR(status), CEF_STR(remainingStr), CEF_STR(detail));
    return 1;
}

stock Event_EmitOdiAll(const type[], const title[], const status[], remaining, const detail[])
{
    foreach (new i : Player)
        Event_EmitOdi(i, type, title, status, remaining, detail);
    return 1;
}

// Sent with the ODI session so a terminal opened mid-event shows the banner.
stock Event_EmitOdiCurrent(playerid)
{
    if (!Event_IsRunning())
        return Event_EmitOdi(playerid, "", "", "idle", 0, "");

    new title[96], remaining = gEvEndsAt - gettime();
    if (remaining < 0)
        remaining = 0;
    Event_Title(title, sizeof title);
    return Event_EmitOdi(playerid, EvTypeCodes[gEvType], title, "running", remaining, "");
}

stock Event_StatusLine(dest[], len)
{
    if (!gSeasonActive)
        return strcopy(dest, "sin temporada activa", len);

    if (Event_IsRunning())
    {
        new title[96], remaining = (gEvEndsAt - gettime()) / 60;
        if (remaining < 0)
            remaining = 0;
        Event_Title(title, sizeof title);
        return format(dest, len, "%s (quedan %d min)", title, remaining + 1);
    }
    if (!gEvAuto)
        return strcopy(dest, "programador pausado por el staff", len);

    new hour, minute, second;
    gettime(hour, minute, second);
    return format(dest, len, "el proximo empieza en %d min", 60 - minute);
}

/* ------------------------------------------------------------------ */
/*  Hooks                                                              */
/* ------------------------------------------------------------------ */

hook OnPlayerConnect(playerid)
{
    EvBar[playerid] = INVALID_PLAYER_BAR_ID;
    gEvParticipant[playerid] = false;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    EvBar[playerid] = INVALID_PLAYER_BAR_ID;
    gEvParticipant[playerid] = false;
    Truck_OnPlayerLeave(playerid);
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    if (Event_IsRunning() && gEvGangZone != -1)
    {
        GangZoneShowForPlayer(playerid, gEvGangZone, EV_ZONE_COLOR);
        GangZoneFlashForPlayer(playerid, gEvGangZone, 0xFFFFFF55);
    }
    return 1;
}

hook OnVehicleDeath(vehicleid, killerid)
{
    #pragma unused killerid
    Truck_OnVehicleDeath(vehicleid);
    return 1;
}

hook OnVehicleStreamIn(vehicleid, forplayerid)
{
    Truck_OnStreamIn(vehicleid, forplayerid);
    return 1;
}

hook OnGameModeExit()
{
    Event_StopScheduler();
    if (Event_IsRunning())
        Event_Cleanup(false);
    return 1;
}
