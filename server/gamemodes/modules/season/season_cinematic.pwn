#include <pp-hooks>

// One cinematic at a time for every eligible player. Camera runs in Pawn,
// black bars and subtitles run in the CEF "cinematic" view.

forward Cine_OnLoaded(seasonid, const code[]);
forward Cine_Begin();
forward Cine_NextStep();
forward Cine_Release();

enum E_CINE_STEP
{
    Float:CsFromX, Float:CsFromY, Float:CsFromZ,
    Float:CsToX, Float:CsToY, Float:CsToZ,
    Float:CsLookFromX, Float:CsLookFromY, Float:CsLookFromZ,
    Float:CsLookToX, Float:CsLookToY, Float:CsLookToZ,
    CsDuration,
    CsSubtitle[256],
    CsAudio[256]
}

new CineSteps[CINE_MAX_STEPS][E_CINE_STEP];
new CineStepCount = 0;
new CineStepIndex = 0;
new CineTimer = -1;
new bool:CinePlaying = false;
new bool:CineLoading = false;
new CineCode[48];
new CineTitle[96];

new CineQueueCode[CINE_QUEUE_SIZE][48];
new CineQueueSeason[CINE_QUEUE_SIZE];
new CineQueueLen = 0;

new bool:CineViewer[MAX_PLAYERS];
new bool:CineAudio[MAX_PLAYERS];
new bool:gCineSkip = false;

hook OnGameModeExit()
{
    if (CineTimer != -1)
    {
        KillTimer(CineTimer);
        CineTimer = -1;
    }
    return 1;
}

hook OnPlayerConnect(playerid)
{
    CineViewer[playerid] = false;
    CineAudio[playerid] = false;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    CineViewer[playerid] = false;
    CineAudio[playerid] = false;
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    #pragma unused killerid, reason
    if (CineViewer[playerid])
        Cine_RemoveViewer(playerid);
    return 1;
}

stock bool:Cine_IsWatching(playerid)
{
    return CineViewer[playerid];
}

stock Season_QueueCinematic(seasonid, const code[])
{
    if (seasonid <= 0 || code[0] == EOS)
        return 0;

    if (CineQueueLen >= CINE_QUEUE_SIZE)
    {
        printf("[season] cinematic queue full, dropping %s", code);
        return 0;
    }

    strcopy(CineQueueCode[CineQueueLen], code, 48);
    CineQueueSeason[CineQueueLen] = seasonid;
    CineQueueLen++;

    if (!CinePlaying && !CineLoading)
        Cine_PlayNext();
    return 1;
}

stock Cine_PlayNext()
{
    if (CineQueueLen == 0)
        return 0;

    new code[48], seasonid = CineQueueSeason[0];
    strcopy(code, CineQueueCode[0], sizeof code);

    for (new i = 1; i < CineQueueLen; i++)
    {
        strcopy(CineQueueCode[i - 1], CineQueueCode[i], 48);
        CineQueueSeason[i - 1] = CineQueueSeason[i];
    }
    CineQueueLen--;

    CineLoading = true;

    new query[640];
    mysql_format(Connection, query, sizeof query,
        "SELECT IFNULL(c.`title`, '') AS `title`, s.`from_x`, s.`from_y`, s.`from_z`, s.`to_x`, s.`to_y`, s.`to_z`, \
         s.`look_from_x`, s.`look_from_y`, s.`look_from_z`, s.`look_to_x`, s.`look_to_y`, s.`look_to_z`, \
         s.`duration_ms`, IFNULL(s.`subtitle`, '') AS `subtitle`, IFNULL(s.`audio_url`, '') AS `audio_url` \
         FROM `season_cinematics` c JOIN `season_cinematic_steps` s ON s.`cinematic_id` = c.`id` \
         WHERE c.`season_id` = %d AND c.`code` = '%e' ORDER BY s.`step_order` ASC LIMIT %d",
        seasonid, code, CINE_MAX_STEPS);
    mysql_tquery(Connection, query, "Cine_OnLoaded", "is", seasonid, code);
    return 1;
}

public Cine_OnLoaded(seasonid, const code[])
{
    #pragma unused seasonid
    CineLoading = false;

    new rows = cache_num_rows();
    if (rows == 0 || gCineSkip)
    {
        gCineSkip = false;
        CineLoading = false;
        printf("[season] cinematic %s skipped", code);
        CallLocalFunction("OnSeasonCinematicEnd", "s", code);
        if (!CinePlaying && !CineLoading)
            Cine_PlayNext();
        return 1;
    }

    CineStepCount = (rows > CINE_MAX_STEPS) ? CINE_MAX_STEPS : rows;
    cache_get_value_name(0, "title", CineTitle, sizeof CineTitle);
    strcopy(CineCode, code, sizeof CineCode);

    for (new r = 0; r < CineStepCount; r++)
    {
        cache_get_value_name_float(r, "from_x", CineSteps[r][CsFromX]);
        cache_get_value_name_float(r, "from_y", CineSteps[r][CsFromY]);
        cache_get_value_name_float(r, "from_z", CineSteps[r][CsFromZ]);
        cache_get_value_name_float(r, "to_x", CineSteps[r][CsToX]);
        cache_get_value_name_float(r, "to_y", CineSteps[r][CsToY]);
        cache_get_value_name_float(r, "to_z", CineSteps[r][CsToZ]);
        cache_get_value_name_float(r, "look_from_x", CineSteps[r][CsLookFromX]);
        cache_get_value_name_float(r, "look_from_y", CineSteps[r][CsLookFromY]);
        cache_get_value_name_float(r, "look_from_z", CineSteps[r][CsLookFromZ]);
        cache_get_value_name_float(r, "look_to_x", CineSteps[r][CsLookToX]);
        cache_get_value_name_float(r, "look_to_y", CineSteps[r][CsLookToY]);
        cache_get_value_name_float(r, "look_to_z", CineSteps[r][CsLookToZ]);
        cache_get_value_name_int(r, "duration_ms", CineSteps[r][CsDuration]);
        cache_get_value_name(r, "subtitle", CineSteps[r][CsSubtitle], 256);
        cache_get_value_name(r, "audio_url", CineSteps[r][CsAudio], 256);

        if (CineSteps[r][CsDuration] < 500)
            CineSteps[r][CsDuration] = 500;
    }

    CinePlaying = true;
    CineStepIndex = 0;

    new viewers = 0;
    foreach (new i : Player)
    {
        if (Cine_CanWatch(i))
        {
            Cine_AddViewer(i);
            viewers++;
        }
    }
    printf("[season] cinematic %s started for %d players", CineCode, viewers);

    CineTimer = SetTimer("Cine_Begin", CINE_START_DELAY_MS, false);
    return 1;
}

stock bool:Cine_CanWatch(playerid)
{
    if (!Season_IsLogged(playerid) || Season_IsInAuth(playerid))
        return false;

    new PLAYER_STATE:pstate = GetPlayerState(playerid);
    if (pstate == PLAYER_STATE_NONE || pstate == PLAYER_STATE_WASTED || pstate == PLAYER_STATE_SPECTATING)
        return false;
    return true;
}

stock Cine_AddViewer(playerid)
{
    CineViewer[playerid] = true;
    CineAudio[playerid] = false;

    if (Odi_IsOpen(playerid))
        Odi_Hide(playerid);
    Season_CloseOtherPanels(playerid);
    TogglePlayerControllable(playerid, false);

    if (Cef_IsBrowserLive(playerid))
    {
        CEF_EmitEvent(playerid, BROWSER_UI, "cine:start", CEF_STR(CineTitle));
        CEF_ToggleHudComponent(playerid, HUD_COMPONENT_ALL, false);
        CEF_SetBrowserVisible(playerid, BROWSER_UI, true);
        CEF_FocusBrowser(playerid, BROWSER_UI, false);
    }
    return 1;
}

stock Cine_RemoveViewer(playerid)
{
    if (!CineViewer[playerid])
        return 0;

    CineViewer[playerid] = false;
    if (CineAudio[playerid])
    {
        StopAudioStreamForPlayer(playerid);
        CineAudio[playerid] = false;
    }

    SetCameraBehindPlayer(playerid);
    TogglePlayerControllable(playerid, true);

    if (Cef_IsBrowserLive(playerid))
        CEF_EmitEvent(playerid, BROWSER_UI, "cine:end");
    Cef_HideBrowser(playerid, true);
    return 1;
}

stock Cine_RunStep()
{
    new s = CineStepIndex;
    foreach (new i : Player)
    {
        if (!CineViewer[i])
            continue;

        InterpolateCameraPos(i,
            CineSteps[s][CsFromX], CineSteps[s][CsFromY], CineSteps[s][CsFromZ],
            CineSteps[s][CsToX], CineSteps[s][CsToY], CineSteps[s][CsToZ],
            CineSteps[s][CsDuration], CAMERA_MOVE);
        InterpolateCameraLookAt(i,
            CineSteps[s][CsLookFromX], CineSteps[s][CsLookFromY], CineSteps[s][CsLookFromZ],
            CineSteps[s][CsLookToX], CineSteps[s][CsLookToY], CineSteps[s][CsLookToZ],
            CineSteps[s][CsDuration], CAMERA_MOVE);

        if (CineSteps[s][CsAudio][0] != EOS)
        {
            PlayAudioStreamForPlayer(i, CineSteps[s][CsAudio]);
            CineAudio[i] = true;
        }

        if (Cef_IsBrowserLive(i))
            CEF_EmitEvent(i, BROWSER_UI, "cine:sub", CEF_STR(CineSteps[s][CsSubtitle]));
    }

    CineTimer = SetTimer("Cine_NextStep", CineSteps[s][CsDuration], false);
    return 1;
}

public Cine_Begin()
{
    CineTimer = -1;
    if (!CinePlaying)
        return 0;
    Cine_RunStep();
    return 1;
}

public Cine_NextStep()
{
    CineTimer = -1;
    if (!CinePlaying)
        return 0;

    CineStepIndex++;
    if (CineStepIndex < CineStepCount)
    {
        Cine_RunStep();
        return 1;
    }

    foreach (new i : Player)
    {
        if (CineViewer[i] && Cef_IsBrowserLive(i))
            CEF_EmitEvent(i, BROWSER_UI, "cine:sub", CEF_STR(""));
    }
    CineTimer = SetTimer("Cine_Release", CINE_END_DELAY_MS, false);
    return 1;
}

public Cine_Release()
{
    CineTimer = -1;
    foreach (new i : Player)
    {
        if (CineViewer[i])
            Cine_RemoveViewer(i);
    }

    CinePlaying = false;
    new code[48];
    strcopy(code, CineCode, sizeof code);
    CallLocalFunction("OnSeasonCinematicEnd", "s", code);

    Cine_PlayNext();
    return 1;
}

// Ends the current cinematic immediately. Used when a story step is stuck.
stock Cine_Skip()
{
    if (CineLoading && !CinePlaying)
    {
        gCineSkip = true;
        return 1;
    }
    if (!CinePlaying)
        return 0;

    if (CineTimer != -1)
    {
        KillTimer(CineTimer);
        CineTimer = -1;
    }

    foreach (new i : Player)
    {
        if (CineViewer[i])
            Cine_RemoveViewer(i);
    }

    CinePlaying = false;
    new code[48];
    strcopy(code, CineCode, sizeof code);
    CallLocalFunction("OnSeasonCinematicEnd", "s", code);
    if (!CinePlaying && !CineLoading)
        Cine_PlayNext();
    return 1;
}
