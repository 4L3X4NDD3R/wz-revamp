#include <pp-hooks>

// One scripted Act 0 fight at a time. Hourly events, county rotation and weather
// stay paused until the fight restores the previous world.

forward Story_IsRunning();
forward Story_CanSpawnVehicle(playerid);
forward Story_OnCinematicEnd(const code[]);
forward Story_OnPlayerReady(playerid);
forward Story_ReapplyPad(playerid);
forward Story_Tick();
forward Story_ArmFight();
forward Story_OnDocs();
forward StoryCarry_Start();
forward StoryCarry_Stop();
forward StoryCarry_Tick();
forward StoryHold_Start();
forward StoryHold_Stop();
forward StoryAlive_Start();
forward StoryAlive_Stop();
forward StoryAlive_Tick();

#define STORY_NONE                      (0)
#define STORY_INTRO                     (1)
#define STORY_FIGHT                     (2)
#define STORY_OUTRO                     (3)
#define STORY_PAY                       (4)

#define STORY_CARRY                     (0)
#define STORY_HOLD                      (1)
#define STORY_ALIVE                     (2)

#define STORY_MAX_EXITS                 (8)
#define STORY_MAX_CLANS                 (16)
#define STORY_ICON_SLOT                 (2)
#define STORY_VEHICLE_DIST              (100.0)
#define STORY_DROP_DIST                 (8.0)
#define STORY_PICKUP_DIST               (2.5)
#define STORY_ARM_MS                    (5000)

new const gStoryCode[][] = {
    "plataforma", "convoy", "bunker", "antena", "tecnico", "frontera",
    "blueberry", "easter", "carretera", "casa", "market", "fortcarson"
};
new const gStoryGesture[] = {
    STORY_CARRY, STORY_CARRY, STORY_HOLD, STORY_CARRY, STORY_ALIVE, STORY_HOLD,
    STORY_CARRY, STORY_CARRY, STORY_HOLD, STORY_CARRY, STORY_CARRY, STORY_HOLD
};
new const gStoryKind[] = {
    EV_KIND_MINI, EV_KIND_MINI, EV_KIND_CANON, EV_KIND_MINI, EV_KIND_MINI, EV_KIND_CANON,
    EV_KIND_MINI, EV_KIND_MINI, EV_KIND_CANON, EV_KIND_MINI, EV_KIND_MINI, EV_KIND_CANON
};
new const gStoryWeather[] = { 8, 8, 9, 1, 9, 7, 1, 16, 19, 9, 5, 7 };
new const bool:gStoryDocs[] = {
    true, true, true, true, true, true,
    true, true, true, true, true, false
};
new const gStoryOpen[][] = {
    "Hay movimiento en la plataforma frente a la costa.",
    "Una columna sale del puerto hacia el norte.",
    "La OTAN vuelve a la presa.",
    "Una antena al norte de Las Venturas esta al aire.",
    "Un hombre sale de la presa hacia Palomino.",
    "Hay movimiento en el cruce de Bayside.",
    "Marcan un galpon en Blueberry.",
    "Un barco va a salir de Easter Basin.",
    "Dos columnas se van a cruzar en Bone County.",
    "Hay una casa marcada.",
    "Un hombre va hacia el deposito de Market.",
    "Las columnas llegan a Fort Carson."
};

new gStoryPhase = STORY_NONE;
new bool:gStoryLoading = false;
new gStoryIndex = -1;
new gStoryTick = -1;
new gStoryArmTimer = -1;
new gStoryWinner = 0;
new bool:gStoryCancel = false;
new bool:gStoryCanon = false;

new gStoryCineIn[40];
new gStoryCineOut[40];

new bool:gStoryHasObj = false;
new Float:gStoryObjX, Float:gStoryObjY, Float:gStoryObjZ, Float:gStoryObjA;
new gStoryObjInterior = 0;
new gStoryObjWorld = 0;

new bool:gStoryHasDrop = false;
new Float:gStoryDropX, Float:gStoryDropY, Float:gStoryDropZ, Float:gStoryDropA;
new gStoryDropInterior = 0;
new gStoryDropWorld = 0;

new gStoryExitCount = 0;
new gStoryExitClan[STORY_MAX_EXITS];
new Float:gStoryExitX[STORY_MAX_EXITS];
new Float:gStoryExitY[STORY_MAX_EXITS];
new Float:gStoryExitZ[STORY_MAX_EXITS];
new Float:gStoryExitA[STORY_MAX_EXITS];

new gStoryPresentCount = 0;
new gStoryPresent[STORY_MAX_CLANS];

new bool:gStoryPad[MAX_PLAYERS];
new Float:gStoryPadX[MAX_PLAYERS];
new Float:gStoryPadY[MAX_PLAYERS];
new Float:gStoryPadZ[MAX_PLAYERS];
new Float:gStoryPadA[MAX_PLAYERS];

new gStoryObject = -1;
new gStoryTruck = 0;
new gStoryDoor = -1;
new gStoryActor = INVALID_ACTOR_ID;
new Float:gStoryActorHp = 100.0;
new gStoryCarrier = INVALID_PLAYER_ID;
new gStoryEscort = INVALID_PLAYER_ID;

public Story_IsRunning()
{
    return (gStoryPhase != STORY_NONE || gStoryLoading) ? 1 : 0;
}

public Story_CanSpawnVehicle(playerid)
{
    if (gStoryPhase != STORY_FIGHT || !gStoryPad[playerid])
        return 0;
    if (GetPlayerInterior(playerid) != 0 || GetPlayerVirtualWorld(playerid) != 0)
        return 0;
    if (!IsPlayerInRangeOfPoint(playerid, STORY_VEHICLE_DIST, gStoryPadX[playerid], gStoryPadY[playerid], gStoryPadZ[playerid]))
        return 0;
    return 1;
}

stock Story_Find(const code[])
{
    for (new i = 0; i < sizeof gStoryCode; i++)
    {
        if (!strcmp(gStoryCode[i], code, true))
            return i;
    }
    return -1;
}

stock Story_FindExit(clanid)
{
    for (new i = 0; i < gStoryExitCount; i++)
    {
        if (gStoryExitClan[i] == clanid)
            return i;
    }
    return -1;
}

stock Story_RememberClan(clanid)
{
    if (clanid <= 0)
        return 0;
    for (new i = 0; i < gStoryPresentCount; i++)
    {
        if (gStoryPresent[i] == clanid)
            return 1;
    }
    if (gStoryPresentCount >= STORY_MAX_CLANS)
        return 0;
    gStoryPresent[gStoryPresentCount++] = clanid;
    return 1;
}

stock Story_ClearPads()
{
    for (new i = 0; i < MAX_PLAYERS; i++)
        gStoryPad[i] = false;
    return 1;
}

stock Story_ClearPoints()
{
    gStoryHasObj = false;
    gStoryHasDrop = false;
    gStoryExitCount = 0;
    gStoryPresentCount = 0;
    gStoryObjInterior = 0;
    gStoryObjWorld = 0;
    gStoryDropInterior = 0;
    gStoryDropWorld = 0;
    return 1;
}

stock Story_PlayerSkin(playerid)
{
    if (Season_ClanId(playerid) > 0 && PlayerClan[playerid][ClanSkin] > 0)
        return PlayerClan[playerid][ClanSkin];
    return Player[playerid][Skin];
}

stock Story_DestroyPlayerVehicle(playerid)
{
    if (PlayerVehicle[playerid] != INVALID_PLAYER_VEHICLE_ID)
    {
        DestroyVehicle(PlayerVehicle[playerid]);
        PlayerVehicle[playerid] = INVALID_PLAYER_VEHICLE_ID;
    }
    return 1;
}

stock Story_HideObjective()
{
    foreach (new i : Player)
    {
        if (IsPlayerConnected(i))
            RemovePlayerMapIcon(i, STORY_ICON_SLOT);
    }
    return 1;
}

stock Story_ShowObjective(Float:x, Float:y, Float:z)
{
    foreach (new i : Player)
    {
        if (Season_IsLogged(i))
            SetPlayerMapIcon(i, STORY_ICON_SLOT, x, y, z, 0, 0, MAPICON_GLOBAL);
    }
    return 1;
}

stock Story_ClearObjects()
{
    StoryCarry_Stop();
    StoryHold_Stop();
    StoryAlive_Stop();
    Story_HideObjective();
    return 1;
}

stock Story_GivePad(playerid)
{
    gStoryPad[playerid] = false;
    new clanid = Season_ClanId(playerid);
    if (clanid <= 0)
        return 0;

    new slot = Story_FindExit(clanid);
    if (slot == -1)
        return 0;

    gStoryPad[playerid] = true;
    gStoryPadX[playerid] = gStoryExitX[slot];
    gStoryPadY[playerid] = gStoryExitY[slot];
    gStoryPadZ[playerid] = gStoryExitZ[slot];
    gStoryPadA[playerid] = gStoryExitA[slot];
    SetSpawnInfo(playerid, 0, Story_PlayerSkin(playerid), gStoryPadX[playerid], gStoryPadY[playerid], gStoryPadZ[playerid], gStoryPadA[playerid]);
    Story_RememberClan(clanid);
    return 1;
}

stock Story_Place(playerid)
{
    if (!Season_IsLogged(playerid))
        return 0;

    if (RandomMode[playerid])
    {
        RandomMode[playerid] = false;
        SetPlayerVirtualWorld(playerid, 0);
    }

    RemovePlayerFromVehicle(playerid);
    Story_DestroyPlayerVehicle(playerid);
    SetPlayerInterior(playerid, 0);
    SetPlayerVirtualWorld(playerid, 0);

    if (!Story_GivePad(playerid))
    {
        TogglePlayerControllable(playerid, false);
        Season_Msg(playerid, "No tenes clan, o tu clan no tiene salida. Esperas afuera del combate.");
        return 0;
    }

    SetPlayerPos(playerid, gStoryPadX[playerid], gStoryPadY[playerid], gStoryPadZ[playerid]);
    SetPlayerFacingAngle(playerid, gStoryPadA[playerid]);
    TogglePlayerControllable(playerid, true);
    Weather_ApplyToPlayer(playerid);
    return 1;
}

public Story_ReapplyPad(playerid)
{
    if (!IsPlayerConnected(playerid) || gStoryPhase != STORY_FIGHT || !gStoryPad[playerid])
        return 0;
    SetPlayerInterior(playerid, 0);
    SetPlayerVirtualWorld(playerid, 0);
    SetPlayerPos(playerid, gStoryPadX[playerid], gStoryPadY[playerid], gStoryPadZ[playerid]);
    SetPlayerFacingAngle(playerid, gStoryPadA[playerid]);
    Weather_ApplyToPlayer(playerid);
    return 1;
}

public Story_OnPlayerReady(playerid)
{
    if (gStoryPhase == STORY_NONE || !Season_IsLogged(playerid))
        return 0;

    Weather_ApplyToPlayer(playerid);
    if (gStoryPhase == STORY_INTRO || gStoryPhase == STORY_OUTRO || gStoryPhase == STORY_PAY)
    {
        TogglePlayerControllable(playerid, false);
        return 1;
    }

    Story_Place(playerid);
    if (gStoryHasObj)
        SetPlayerMapIcon(playerid, STORY_ICON_SLOT, gStoryObjX, gStoryObjY, gStoryObjZ, 0, 0, MAPICON_GLOBAL);
    else if (gStoryHasDrop)
        SetPlayerMapIcon(playerid, STORY_ICON_SLOT, gStoryDropX, gStoryDropY, gStoryDropZ, 0, 0, MAPICON_GLOBAL);
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    if (gStoryPhase == STORY_NONE)
        return 1;
    SetTimerEx("Story_ReapplyPad", 200, false, "i", playerid);
    if (gStoryPhase == STORY_FIGHT && !gStoryPad[playerid] && Season_ClanId(playerid) == 0)
        TogglePlayerControllable(playerid, false);
    return 1;
}

hook OnGameModeExit()
{
    if (gStoryTick != -1)
    {
        KillTimer(gStoryTick);
        gStoryTick = -1;
    }
    if (gStoryArmTimer != -1)
    {
        KillTimer(gStoryArmTimer);
        gStoryArmTimer = -1;
    }
    return 1;
}

stock Story_SendHome(playerid)
{
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged])
        return 0;

    RemovePlayerFromVehicle(playerid);
    Story_DestroyPlayerVehicle(playerid);

    new Float:x, Float:y, Float:z, Float:a;
    new clanid = Season_ClanId(playerid);
    if (clanid > 0)
    {
        x = PlayerClan[playerid][ClanSpawnX];
        y = PlayerClan[playerid][ClanSpawnY];
        z = PlayerClan[playerid][ClanSpawnZ];
        a = PlayerClan[playerid][ClanSpawnA];
    }
    else
        GetNoClanSpawnForBoundary(GetActiveBoundaryID(), x, y, z, a);

    SetPlayerInterior(playerid, 0);
    SetPlayerVirtualWorld(playerid, 0);
    SetSpawnInfo(playerid, 0, Story_PlayerSkin(playerid), x, y, z, a);
    SetPlayerPos(playerid, x, y, z);
    SetPlayerFacingAngle(playerid, a);
    TogglePlayerControllable(playerid, true);
    gStoryPad[playerid] = false;
    return 1;
}

stock Story_RestoreWorld()
{
    if (gStoryTick != -1)
    {
        KillTimer(gStoryTick);
        gStoryTick = -1;
    }
    if (gStoryArmTimer != -1)
    {
        KillTimer(gStoryArmTimer);
        gStoryArmTimer = -1;
    }

    Story_ClearObjects();

    foreach (new i : Player)
    {
        if (Season_IsLogged(i))
            Story_SendHome(i);
    }

    Boundary_ReleaseForStory();
    foreach (new i : Player)
    {
        if (Season_IsLogged(i) && !RandomMode[i])
            AssignBoundariesFromActiveBoundary(i);
    }

    Zones_SetStoryMode(false);
    SetTimer("ReloadPickupsForActiveBoundary", 300, false);
    Weather_Unlock();

    if (gStoryCanon)
        CallLocalFunction("OnSeasonCanonRunning", "i", 0);

    gStoryPhase = STORY_NONE;
    gStoryLoading = false;
    gStoryIndex = -1;
    gStoryWinner = 0;
    gStoryCancel = false;
    gStoryCanon = false;
    Story_ClearPads();
    Story_ClearPoints();
    printf("[story] world restored");
    return 1;
}

stock Story_QueueCine(bool:intro)
{
    if (gSeasonId <= 0 || gStoryIndex < 0)
    {
        Story_OnCinematicEnd(intro ? gStoryCineIn : gStoryCineOut);
        return 0;
    }
    return Season_QueueCinematic(gSeasonId, intro ? gStoryCineIn : gStoryCineOut);
}

stock Story_Deploy()
{
    Zones_SetStoryMode(true);
    Pickups_HideForStory();
    Airdrop_CancelAll();

    foreach (new i : Player)
    {
        if (Season_IsLogged(i))
            Story_Place(i);
    }

    if (gStoryHasObj)
        Story_ShowObjective(gStoryObjX, gStoryObjY, gStoryObjZ);
    else if (gStoryHasDrop)
        Story_ShowObjective(gStoryDropX, gStoryDropY, gStoryDropZ);

    if (gStoryGesture[gStoryIndex] == STORY_CARRY)
        StoryCarry_Start();
    else if (gStoryGesture[gStoryIndex] == STORY_HOLD)
        StoryHold_Start();
    else
        StoryAlive_Start();

    if (gStoryTick == -1)
        gStoryTick = SetTimer("Story_Tick", 500, true);

    gStoryCanon = (gStoryKind[gStoryIndex] == EV_KIND_CANON);
    if (gStoryCanon)
        CallLocalFunction("OnSeasonCanonRunning", "i", 1);

    Season_MsgAll("El combate empezo.");
    printf("[story] fight %s started", gStoryCode[gStoryIndex]);
    return 1;
}

stock Story_Pay()
{
    if (gStoryPhase == STORY_PAY || gStoryPhase == STORY_NONE)
        return 0;
    gStoryPhase = STORY_PAY;

    if (gStoryCancel || gStoryWinner <= 0)
        return Story_RestoreWorld();

    new kind = gStoryKind[gStoryIndex];
    new money = (kind == EV_KIND_CANON) ? EV_MONEY_CANON : EV_MONEY_MINI;
    new activity[16];
    strcopy(activity, (kind == EV_KIND_CANON) ? "story_canon" : "story_mini", sizeof activity);

    if (kind == EV_KIND_CANON)
        CallLocalFunction("OnSeasonCanonWon", "i", gStoryWinner);

    Season_GrantClan(gStoryWinner, activity, EV_CLAN_INFLUENCE, gStoryCode[gStoryIndex]);

    new line[144], tag[16];
    Event_ClanTagById(gStoryWinner, tag, sizeof tag);
    format(line, sizeof line, "Despues del combate, [%s] se queda con %s.", tag, gStoryCode[gStoryIndex]);
    Season_MsgAll(line);

    foreach (new i : Player)
    {
        if (!Season_IsLogged(i) || Season_ClanId(i) != gStoryWinner)
            continue;
        new got = Season_Grant(i, activity, EV_PARTICIPANT_INFLUENCE, gStoryCode[gStoryIndex]);
        Season_GiveMoney(i, money);
        if (got > 0)
            format(line, sizeof line, "+%d influencia personal y +$%d.", got, money);
        else
            format(line, sizeof line, "+$%d.", money);
        Season_Msg(i, line);
        CallLocalFunction("OnSeasonEventReward", "ii", i, kind);
    }

    if (!gStoryDocs[gStoryIndex] || gSeasonId <= 0)
        return Story_RestoreWorld();

    new okCode[24], noCode[24], query[256];
    format(okCode, sizeof okCode, "a0_%s_ok", gStoryCode[gStoryIndex]);
    format(noCode, sizeof noCode, "a0_%s_no", gStoryCode[gStoryIndex]);
    mysql_format(Connection, query, sizeof query,
        "SELECT `id`, `code` FROM `odi_documents` WHERE `season_id` = %d AND (`code` = '%e' OR `code` = '%e')",
        gSeasonId, okCode, noCode);
    mysql_tquery(Connection, query, "Story_OnDocs", "");
    return 1;
}

public Story_OnDocs()
{
    if (gStoryPhase != STORY_PAY)
        return 0;

    new rows = cache_num_rows();
    for (new r = 0; r < rows; r++)
    {
        new docid, code[32], ok;
        cache_get_value_name_int(r, "id", docid);
        cache_get_value_name(r, "code", code, sizeof code);
        ok = (strfind(code, "_ok", true) != -1);

        if (ok)
        {
            Event_InsertAccess(gStoryWinner, docid, 0);
            Odi_NotifyUnlock(gStoryWinner, docid, 0, code);
            continue;
        }

        for (new c = 0; c < gStoryPresentCount; c++)
        {
            if (gStoryPresent[c] == gStoryWinner)
                continue;
            Event_InsertAccess(gStoryPresent[c], docid, 0);
            Odi_NotifyUnlock(gStoryPresent[c], docid, 0, code);
        }
    }

    if (rows == 0)
        printf("[story] no odi docs for %s", gStoryCode[gStoryIndex]);

    Story_RestoreWorld();
    return 1;
}

public Story_OnCinematicEnd(const code[])
{
    if (gStoryPhase == STORY_NONE)
        return 0;
    if (strcmp(code, gStoryCineIn) != 0 && strcmp(code, gStoryCineOut) != 0)
        return 0;

    if (gStoryCancel)
        return Story_RestoreWorld();

    if (gStoryPhase == STORY_INTRO)
    {
        if (gStoryArmTimer != -1)
            return 1;
        foreach (new i : Player)
        {
            if (Season_IsLogged(i))
                TogglePlayerControllable(i, false);
        }
        Season_MsgAll("El combate empieza en cinco segundos.");
        printf("[story] arm 5s");
        gStoryArmTimer = SetTimer("Story_ArmFight", STORY_ARM_MS, false);
        return 1;
    }

    if (gStoryPhase == STORY_OUTRO)
        return Story_Pay();
    return 0;
}

public Story_ArmFight()
{
    gStoryArmTimer = -1;
    if (gStoryPhase != STORY_INTRO)
        return 0;
    if (gStoryCancel)
        return Story_RestoreWorld();
    gStoryPhase = STORY_FIGHT;
    Story_Deploy();
    return 1;
}

public Story_Tick()
{
    if (gStoryPhase != STORY_FIGHT || gStoryIndex < 0)
        return 0;
    if (gStoryGesture[gStoryIndex] == STORY_CARRY)
        StoryCarry_Tick();
    else if (gStoryGesture[gStoryIndex] == STORY_ALIVE)
        StoryAlive_Tick();
    return 1;
}

stock Story_Win(clanid)
{
    if (gStoryPhase != STORY_FIGHT || clanid <= 0)
        return 0;
    gStoryWinner = clanid;
    gStoryPhase = STORY_OUTRO;
    Story_ClearObjects();
    if (gStoryTick != -1)
    {
        KillTimer(gStoryTick);
        gStoryTick = -1;
    }
    printf("[story] winner %d on %s", clanid, gStoryCode[gStoryIndex]);
    Story_QueueCine(false);
    return 1;
}

stock Story_NoWinner(const reason[])
{
    if (gStoryPhase != STORY_FIGHT && gStoryPhase != STORY_INTRO)
        return 0;
    gStoryCancel = true;
    gStoryWinner = 0;
    Season_MsgAll(reason);
    printf("[story] no winner on %s", gStoryCode[gStoryIndex]);
    if (gStoryPhase == STORY_INTRO || gStoryPhase == STORY_OUTRO)
        return Cine_Skip();
    return Story_RestoreWorld();
}

stock Story_ReadPoints()
{
    Story_ClearPoints();
    new rows = cache_num_rows();
    for (new r = 0; r < rows; r++)
    {
        new kind[16], clanid, interior, world;
        new Float:x, Float:y, Float:z, Float:a;
        cache_get_value_name(r, "kind", kind, sizeof kind);
        cache_get_value_name_int(r, "clan_id", clanid);
        cache_get_value_name_float(r, "x", x);
        cache_get_value_name_float(r, "y", y);
        cache_get_value_name_float(r, "z", z);
        cache_get_value_name_float(r, "a", a);
        cache_get_value_name_int(r, "interior", interior);
        cache_get_value_name_int(r, "world", world);

        if (!strcmp(kind, "salida", true))
        {
            if (gStoryExitCount >= STORY_MAX_EXITS)
                continue;
            gStoryExitClan[gStoryExitCount] = clanid;
            gStoryExitX[gStoryExitCount] = x;
            gStoryExitY[gStoryExitCount] = y;
            gStoryExitZ[gStoryExitCount] = z;
            gStoryExitA[gStoryExitCount] = a;
            gStoryExitCount++;
        }
        else if (!strcmp(kind, "objeto", true))
        {
            gStoryHasObj = true;
            gStoryObjX = x;
            gStoryObjY = y;
            gStoryObjZ = z;
            gStoryObjA = a;
            gStoryObjInterior = interior;
            gStoryObjWorld = world;
        }
        else if (!strcmp(kind, "entrega", true))
        {
            gStoryHasDrop = true;
            gStoryDropX = x;
            gStoryDropY = y;
            gStoryDropZ = z;
            gStoryDropA = a;
            gStoryDropInterior = interior;
            gStoryDropWorld = world;
        }
    }
    return 1;
}

stock Story_MissingClan()
{
    foreach (new i : Player)
    {
        if (!Season_IsLogged(i))
            continue;
        new clanid = Season_ClanId(i);
        if (clanid <= 0)
            continue;
        new slot = Story_FindExit(clanid);
        if (slot == -1)
            return clanid;
        if (gStoryExitZ[slot] == 0.0 && gStoryExitX[slot] == 0.0 && gStoryExitY[slot] == 0.0)
            return clanid;
    }
    return 0;
}

stock Story_Begin()
{
    new gesture = gStoryGesture[gStoryIndex];
    if ((gesture == STORY_CARRY || gesture == STORY_ALIVE) && (!gStoryHasObj || !gStoryHasDrop))
        return 0;

    new missing = Story_MissingClan();
    if (missing > 0)
        return -missing;

    gStoryPhase = STORY_INTRO;
    gStoryWinner = 0;
    gStoryCancel = false;
    gStoryCanon = false;
    gStoryCarrier = INVALID_PLAYER_ID;
    gStoryEscort = INVALID_PLAYER_ID;
    gStoryObject = -1;
    gStoryTruck = 0;
    gStoryDoor = -1;
    gStoryActor = INVALID_ACTOR_ID;
    Story_ClearPads();

    // The first fight opens the act with the season trailer, not a location sting.
    if (gStoryIndex == 0)
        format(gStoryCineIn, sizeof gStoryCineIn, "a0_acto0");
    else
        format(gStoryCineIn, sizeof gStoryCineIn, "a0_%s_in", gStoryCode[gStoryIndex]);
    format(gStoryCineOut, sizeof gStoryCineOut, "a0_%s_out", gStoryCode[gStoryIndex]);

    Weather_Lock(gStoryWeather[gStoryIndex]);
    Boundary_HoldForStory();
    Season_MsgAll(gStoryOpen[gStoryIndex]);
    printf("[story] intro %s", gStoryCode[gStoryIndex]);
    Story_QueueCine(true);
    return 1;
}

CMD:evento(playerid, params[])
{
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);

    new action[16], extra[16];
    if (sscanf(params, "s[16]S()[16]", action, extra))
        return Season_Error(playerid, "Uso: /evento empezar <id> | ganar <clanid> | cancelar | seguir");

    if (!strcmp(action, "seguir", true))
    {
        if (gStoryArmTimer != -1)
        {
            KillTimer(gStoryArmTimer);
            gStoryArmTimer = -1;
            Story_ArmFight();
            return 1;
        }
        if (gStoryPhase != STORY_INTRO && gStoryPhase != STORY_OUTRO)
            return Season_Error(playerid, "No hay un video de historia en curso.");
        Cine_Skip();
        Season_Msg(playerid, "Video cortado.");
        return 1;
    }

    if (!strcmp(action, "cancelar", true))
    {
        if (gStoryPhase == STORY_NONE || gStoryPhase == STORY_PAY)
            return Season_Error(playerid, "No hay un combate de historia en curso.");
        gStoryCancel = true;
        gStoryWinner = 0;
        Season_MsgAll("El combate se cancelo. No hay ganador.");
        if (gStoryArmTimer != -1)
        {
            KillTimer(gStoryArmTimer);
            gStoryArmTimer = -1;
            return Story_RestoreWorld();
        }
        if (gStoryPhase == STORY_INTRO || gStoryPhase == STORY_OUTRO)
            Cine_Skip();
        else
            Story_RestoreWorld();
        return 1;
    }

    if (!strcmp(action, "ganar", true))
    {
        new clanid;
        if (sscanf(extra, "i", clanid) || clanid <= 0)
            return Season_Error(playerid, "Uso: /evento ganar <clanid>");
        if (gStoryPhase != STORY_FIGHT)
            return Season_Error(playerid, "El combate no esta en curso.");
        Story_Win(clanid);
        return 1;
    }

    if (!gSeasonActive)
        return Season_Error(playerid, "No hay una temporada activa.");
    if (gStoryPhase != STORY_NONE || gStoryLoading)
        return Season_Error(playerid, "Ya hay un combate de historia en curso.");
    if (Event_IsRunning() || gManualOpen)
        return Season_Error(playerid, "Hay otro evento en curso.");

    if (strcmp(action, "empezar", true) != 0)
        return Season_Error(playerid, "Uso: /evento empezar <id> | ganar <clanid> | cancelar | seguir");

    new index = Story_Find(extra);
    if (index == -1)
        return Season_Error(playerid, "Uso: /evento empezar <id>");

    gStoryIndex = index;
    gStoryLoading = true;
    yield 1;
    new query[192];
    mysql_format(Connection, query, sizeof query,
        "SELECT `kind`, `clan_id`, `x`, `y`, `z`, `a`, `interior`, `world` FROM `season_story_points` WHERE `code` = '%e'",
        gStoryCode[index]);
    await mysql_aquery(Connection, query);
    if (!IsPlayerConnected(playerid))
    {
        gStoryIndex = -1;
        gStoryLoading = false;
        return 1;
    }

    Story_ReadPoints();
    new started = Story_Begin();
    gStoryLoading = false;
    if (started == 0)
    {
        gStoryIndex = -1;
        Story_ClearPoints();
        return Season_Error(playerid, "Faltan el objeto o la entrega. Marcalos con /eventopos.");
    }
    if (started < 0)
    {
        new missing = -started;
        gStoryIndex = -1;
        Story_ClearPoints();
        new line[96];
        format(line, sizeof line, "El clan %d no tiene salida guardada.", missing);
        return Season_Error(playerid, line);
    }
    return 1;
}

CMD:eventopos(playerid, params[])
{
    if (!Season_HasStaffLevel(playerid, 3))
        return Season_Error(playerid, SEASON_DENY_TEXT);

    new code[16], kind[16], clanid;
    if (sscanf(params, "s[16]s[16]I(0)", code, kind, clanid))
        return Season_Error(playerid, "Uso: /eventopos <id> salida <clanid> | objeto | entrega");
    if (Story_Find(code) == -1)
        return Season_Error(playerid, "Combate desconocido.");

    new bool:exitPoint = !strcmp(kind, "salida", true);
    if (strcmp(kind, "objeto", true) != 0 && strcmp(kind, "entrega", true) != 0 && !exitPoint)
        return Season_Error(playerid, "El tipo tiene que ser salida, objeto o entrega.");
    if (exitPoint && clanid <= 0)
        return Season_Error(playerid, "La salida necesita el id del clan.");
    if (!exitPoint)
        clanid = 0;

    new interior = GetPlayerInterior(playerid);
    new world = GetPlayerVirtualWorld(playerid);
    if (exitPoint && (interior != 0 || world != 0))
        return Season_Error(playerid, "La salida tiene que estar en el mundo principal.");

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
    new query[384];
    mysql_format(Connection, query, sizeof query,
        "INSERT INTO `season_story_points` (`code`, `kind`, `clan_id`, `x`, `y`, `z`, `a`, `interior`, `world`) \
         VALUES ('%e', '%e', %d, %f, %f, %f, %f, %d, %d) \
         ON DUPLICATE KEY UPDATE `x` = VALUES(`x`), `y` = VALUES(`y`), `z` = VALUES(`z`), `a` = VALUES(`a`), \
         `interior` = VALUES(`interior`), `world` = VALUES(`world`)",
        code, kind, clanid, x, y, z, a, interior, world);
    await mysql_aquery(Connection, query);
    if (!IsPlayerConnected(playerid))
        return 1;

    new line[144];
    if (exitPoint)
        format(line, sizeof line, "Salida de %s guardada para el clan %d.", code, clanid);
    else
        format(line, sizeof line, "Punto %s de %s guardado.", kind, code);
    Season_Msg(playerid, line);
    printf("[story] point %s %s clan %d", code, kind, clanid);
    return 1;
}
