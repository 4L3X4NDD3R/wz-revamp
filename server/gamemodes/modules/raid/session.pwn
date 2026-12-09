#define MAX_RAID_TIME   (2 * 60)  // 2 minutos
#define TIME_TO_START   (1 * 60)   // 1 minuto en bunker
#define MAX_RAIDS       100

#include <pp-hooks>
#include "modules/raid/extraction.pwn"

enum E_SESSION_STATUS
{
    SESSION_WAITING,
    SESSION_SPAWNING,
    SESSION_ACTIVE,
    SESSION_FINISHED,
    SESSION_CANCELLED
};

enum E_RAID
{
    ID,
    Status,
    Timer
}

new Raid[MAX_RAIDS][E_RAID];

enum E_PLAYER_RAID_STATUS
{
    PLAYER_CONNECTING,
    PLAYER_ALIVE,
    PLAYER_DEAD,
    PLAYER_EXTRACTING,
    PLAYER_EXTRACTED
};

enum E_PLAYER_RAID
{
    RaidID,
    RaidStatus,
    Spawned
}

new PlayerRaid[MAX_PLAYERS][E_PLAYER_RAID];

new Float:randomCoords[][3] =
{
    { 2150.5, -1300.3, 25.0 },
    { 2200.7, -1350.8, 30.0 },
    { 2250.2, -1400.1, 28.5 },
    { 2300.9, -1450.6, 32.0 },
    { 2350.4, -1500.4, 27.5 }
};

stock GetDBStatus(status, dest[], size)
{
    switch (status)
    {
        case SESSION_WAITING: format(dest, size, "waiting");
        case SESSION_SPAWNING: format(dest, size, "spawning");
        case SESSION_ACTIVE: format(dest, size, "active");
        case SESSION_FINISHED: format(dest, size, "finished");
        case SESSION_CANCELLED: format(dest, size, "cancelled");
        default:
            format(dest, size, "unknown");
    }

    return 1;
}

// ======================================================
//  INICIAR LA FASE DE PREPARACIÓN (BUNKER)
// ======================================================

new bunkertimer;

CMD:raid(playerid, params[])
{
    yield 1;
    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "INSERT INTO `raids` (`status`) VALUES ('%s')", "waiting"
                );
    await mysql_aquery(Connection, szQuery);
    if (!IsPlayerConnected(playerid))
        return 1;

    new raidid = cache_insert_id();

    PlayerRaid[playerid][RaidID] = raidid;
    Raid[raidid][ID] = raidid;

    InitPreparation(raidid);

    InitRaidExtractions();
    return 1;
}

stock InitPreparation(raidid)
{
    Raid[raidid][Timer]  = TIME_TO_START;
    Raid[raidid][Status] = SESSION_WAITING;

    bunkertimer = SetTimerEx("UpdateBunkerTime", 1000, true, "i", raidid);

    // Enviar a todos al bunker
    foreach (new i : Player)
    {
        PlayerRaid[i][RaidStatus] = PLAYER_CONNECTING;
        PlayerRaid[i][Spawned] = 0;

        SetPlayerPos(i, 3695.4036, 472.0558, 25.0);
        SetPlayerInterior(i, 0);
        SetPlayerVirtualWorld(i, 0);

        SendClientMessage(i, -1, "[RAID] Te encuentras en el bunker. La misión comenzará pronto.");
    }
    return 1;
}


// ======================================================
//  TIMER DEL BUNKER (CUENTA REGRESIVA DE 2 MINUTOS)
// ======================================================

forward UpdateBunkerTime(raidid);
public UpdateBunkerTime(raidid)
{
    Raid[raidid][Timer]--;

    format(szString, sizeof(szString), "~w~Faltan %d segundos", Raid[raidid][Timer]);
    GameTextForAll(szString, 1000, 6);

    // Anuncio cada 30 sec
    if (Raid[raidid][Timer] % 30 == 0)
    {
        format(szString, sizeof(szString), "[RAID] La mision inicia en %d segundos.", Raid[raidid][Timer]);
        SendClientMessageToAll(-1, szString);
    }

    if (Raid[raidid][Timer] <= 0)
    {
        KillTimer(bunkertimer);
        InitCinematic(raidid);
    }

    return 1;
}


// ======================================================
//  CINEMÁTICA DE ENTRADA
// ======================================================

InitCinematic(raidid)
{
    Raid[raidid][Status] = SESSION_SPAWNING;

    foreach (new i : Player)
    {
        if (PlayerRaid[i][RaidStatus] == PLAYER_CONNECTING)
        {
            // Audio
            PlayAudioStreamForPlayer(i, "noturlyet.com/raid_audio.mp3");

            // Cinemática de cámara
            InterpolateCameraPos(i,
                                 3695.4775, 390.6951, 25.0,
                                 3695.4036, 472.0558, 25.0,
                                 8000, CAMERA_MOVE);

            InterpolateCameraLookAt(i,
                                    3695.4775, 390.6951, 25.0,
                                    3695.4036, 472.0558, 25.0,
                                    8000, CAMERA_MOVE);
        }
    }

    // Esperar 8 segundos y comenzar el raid
    SetTimerEx("InitRaid", 8000, false, "i", raidid);
    return 1;
}


// ======================================================
//  INICIO OFICIAL DE LA RAID
// ======================================================

forward InitRaid(raidid);
public InitRaid(raidid)
{
    Raid[raidid][Status] = SESSION_ACTIVE;
    Raid[raidid][Timer]  = MAX_RAID_TIME;

    foreach (new i : Player)
    {
        if (PlayerRaid[i][RaidStatus] == PLAYER_CONNECTING)
        {
            SpawnRaidPlayer(i);
            SetCameraBehindPlayer(i);
        }

        SendClientMessage(i, 0x33CCFFFF, "[RAID] La operación ha comenzado. Mantente con vida y extrae.");
    }

    SetTimer("RaidTick", 1000, true);
    return 1;
}


// ======================================================
//  SPAWN INDIVIDUAL DE JUGADOR
// ======================================================

SpawnRaidPlayer(playerid)
{
    if (PlayerClan[playerid][ClanID] == 0)
    {
        new idx = random(sizeof(randomCoords));

        SetSpawnInfo(playerid, 0, Player[playerid][Skin],
                     randomCoords[idx][0],
                     randomCoords[idx][1],
                     randomCoords[idx][2],
                     0.0);
    }
    else
    {
        SetSpawnInfo(playerid, 0, Player[playerid][Skin], PlayerClan[playerid][ClanSpawnX], PlayerClan[playerid][ClanSpawnY], PlayerClan[playerid][ClanSpawnZ], PlayerClan[playerid][SpawnAngle]);
    }

    SpawnPlayer(playerid);

    PlayerRaid[playerid][Spawned] = 1;
    PlayerRaid[playerid][RaidStatus] = PLAYER_ALIVE;

    return 1;
}


// ======================================================
//  TIMER PRINCIPAL DEL RAID (20 MIN)
// ======================================================

forward RaidTick();
public RaidTick()
{
    for (new raidid = 0; raidid < MAX_RAIDS; raidid++)
    {
        if (Raid[raidid][Status] != SESSION_ACTIVE) continue;

        Raid[raidid][Timer]--;

        if (Raid[raidid][Timer] % 60 == 0)
        {
            format(szString, sizeof(szString), "[RAID] Quedan %d minutos.", Raid[raidid][Timer] / 60);
            SendClientMessageToAll(-1, szString);
        }

        if (Raid[raidid][Timer] <= 0)
            EndRaid(raidid);
    }
    return 1;
}

forward ExtractPlayer(playerid);
public ExtractPlayer(playerid)
{
    PlayerRaid[playerid][RaidStatus] = PLAYER_EXTRACTED;
    SendClientMessage(playerid, COLOR_GREEN, "[RAID] Has sido extraído con éxito.");

    SendToBunker(playerid);
    return 1;
}

stock EndRaid(raidid)
{
    Raid[raidid][Status] = SESSION_FINISHED;

    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "UPDATE `raids` SET `status` = '%s' WHERE `id` = %d",
                 "finished", raidid
                );

    mysql_query(Connection, szQuery, false);

    foreach (new i : Player)
    {
        if (PlayerRaid[i][RaidStatus] == PLAYER_ALIVE)
        {
            SendClientMessage(i, COLOR_CRIMSON, "[RAID] No has extraido antes de que finalice la mision, seras exterminado inmediatamente.");
            SendToBunker(i);
        }
        if (PlayerRaid[i][RaidStatus] != PLAYER_EXTRACTED)
        {
            SendClientMessage(i, COLOR_CRIMSON, "[RAID] La misión ha terminado.");
            SendToBunker(i);
        }
    }

    SendClientMessageToAll(-1, "[RAID] La misión ha terminado.");
    return 1;
}

hook OnPlayerEnterDynamicCP(playerid, checkpointid)
{
    for (new i; i < sizeof(ExtractPoints); i++)
    {
        new Float:x = ExtractPoints[i][0];
        new Float:y = ExtractPoints[i][1];
        new Float:z = ExtractPoints[i][2];
        // if (GetDynamicCPPos(checkpointid, x, y, z))
        // {
        //     SendClientMessage(playerid, COLOR_GREEN, "Has entrado en un punto de extracción.");
        //     SetTimerEx("ExtractPlayer", 5000, false, "i", playerid); // Espera 5 segundos antes de extraer
        //     PlayerRaid[playerid][RaidStatus] = PLAYER_EXTRACTING;
        //     return 1;
        // }
    }
    return 0;
}

hook OnPlayerLeaveDynamicCP(playerid, checkpointid)
{
    if (PlayerRaid[playerid][RaidStatus] == PLAYER_EXTRACTING)
    {
        SendClientMessage(playerid, COLOR_CRIMSON, "Has salido del punto de extracción.");
    }
    return 1;
}


stock SendToBunker(playerid)
{
    SetPlayerPos(playerid, 3695.4036, 472.0558, 25.0);
    SetPlayerInterior(playerid, 0);
    SetPlayerVirtualWorld(playerid, 0);
    ResetPlayerWeapons(playerid);

    return 1;
}