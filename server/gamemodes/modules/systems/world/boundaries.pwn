#include <pp-hooks>

// RandomMode is defined in random.pwn which is included before this module
// No need to declare it here, it's already available

// define EPS (epsilon for float comparisons) before including boundaries.inc
#if !defined EPS
#define EPS 0.0001
#endif

// define B_NUMBER before including boundaries.inc (it will be redefined, that's ok)
#if defined B_NUMBER
#undef B_NUMBER
#endif
#define B_NUMBER 5
#pragma warning push
#pragma warning disable 201  // disable redefinition warning for B_NUMBER
#include <boundaries.inc>
#pragma warning pop

// boundaries.inc is already included in gm.pwn with B_NUMBER = 5
// all functions from boundaries.inc are available here

// boundary zone enum
enum E_BOUNDARY_ZONE
{
    BOUNDARY_LOS_SANTOS = 0,
    BOUNDARY_SAN_FIERRO = 1,
    BOUNDARY_LAS_VENTURAS = 2,
    BOUNDARY_RED_COUNTRY = 3,
    BOUNDARY_TIERRA_ROBADA = 4
}

#define MAX_BOUNDARIES 5
#define BOUNDARY_ROTATION_SECONDS (6 * 60 * 60)
#define BOUNDARY_ROTATION_TIME    (BOUNDARY_ROTATION_SECONDS * 1000)

// boundary names
new BoundaryNames[MAX_BOUNDARIES][32] = {
    "Los Santos",
    "San Fierro",
    "Las Venturas",
    "Red Country",
    "Tierra Robada"
};

// boundary vertices
// IMPORTANT: El sistema cierra automaticamente el poligono (conecta el ultimo vertice con el primero)
// Formato: { x1, y1, x2, y2, ..., xn, yn } - NO repitas el primer punto al final
// Orden: Puedes ir en sentido horario o antihorario, pero manten el orden
// Minimo: 3 vertices (6 elementos en el array)

// Los Santos boundary (8 vertices = 16 elementos)
new Float:LosSantosVertices[] = {
    150.0, -3000.0,   // Vertice 1
    3000.0, -3000.0,  // Vertice 2
    3000.0, 300.0,    // Vertice 3
    875.0, -424.0,    // Vertice 4
    894.0, -601.0,    // Vertice 5
    -23.0, -1015.0,   // Vertice 6
    -18.0, -2384.0,   // Vertice 7
    154.0, -2574.0    // Vertice 8 (NO repitas el primero)
};

// San Fierro boundary (9 vertices = 18 elementos)
new Float:SanFierroVertices[] = {
    -3000.0, 1850.0,  // Vertice 1
    -1241.0, 1521.0,  // Vertice 2
    -857.0, 557.0,    // Vertice 3
    -1032.0, -80.0,   // Vertice 4
    -1166.0, -652.0,  // Vertice 5
    -1516.0, -881.0,  // Vertice 6
    -1914.0, -1422.0, // Vertice 7
    -2443.0, -896.0,  // Vertice 8
    -3000.0, -956.0   // Vertice 9
};

// Las Venturas boundary (6 vertices = 12 elementos)
new Float:LasVenturasVertices[] = {
    827.0, 867.0,     // Vertice 1
    520.0, 1984.0,    // Vertice 2
    624.0, 3000.0,    // Vertice 3
    3000.0, 3000.0,   // Vertice 4
    3000.0, 407.0,    // Vertice 5
    1128.0, 633.0     // Vertice 6
};

// Tierra Robada boundary (8 vertices = 16 elementos)
new Float:TierraRobadaVertices[] = {
    827.0, 867.0,     // Vertice 1
    222.0, 198.0,     // Vertice 2
    -837.0, 379.0,    // Vertice 3
    -1413.0, 1016.0,  // Vertice 4
    -1417.0, 1416.0,  // Vertice 5
    -3000.0, 1622.0,  // Vertice 6
    -3000.0, 3000.0,  // Vertice 7
    827.0, 3000.0     // Vertice 8
};

// Red Country boundary (13 vertices = 26 elementos)
new Float:RedCountryVertices[] = {
    3000.0, 530.0,    // Vertice 1
    827.0, 867.0,     // Vertice 2
    -967.0, 442.0,    // Vertice 3
    -1100.0, 418.0,   // Vertice 4
    -1751.0, -704.0,  // Vertice 5
    -3000.0, -800.0,  // Vertice 6
    -3000.0, -3000.0, // Vertice 7
    150.0, -3000.0,   // Vertice 8
    40.0, -1971.0,    // Vertice 9
    188.0, -943.0,    // Vertice 10
    1147.0, -624.0,   // Vertice 11
    1735.0, -749.0,   // Vertice 12
    3000.0, -810.0    // Vertice 13
};

// boundary IDs returned by CreateBoundaries()
new BoundaryIDs[MAX_BOUNDARIES] = { B_NONE, ... };

// current active boundary
new ActiveBoundaryID = BOUNDARY_LOS_SANTOS;
new RotationTimer = -1;
new bool:gBoundaryStoryHold = false;
new gBoundaryHoldRemaining = 0;
new bool:BoundaryStateReady = false;
new BoundaryRotationRemainderSeconds = 0;
new BoundaryStateLoadedTick = 0;

// forward declarations
forward OnBoundaryRotation();
forward OnBoundaryRotationKickoff();
forward InitBoundariesSystem();
forward LoadBoundaryState();

// initialize boundaries system
public InitBoundariesSystem()
{
    // Note: We need to access b_maxid from boundaries.inc to debug
    // But since it's not exported, we'll just try to create all boundaries
    printf("[BOUNDARIES DEBUG] B_NUMBER = %d, attempting to create 5 boundaries", B_NUMBER);
    
    // create boundaries directly using CreateBoundaries()
    // Los Santos: 8 vertices = 16 elementos
    printf("[BOUNDARIES DEBUG] Creating Los Santos boundary, points = %d", sizeof(LosSantosVertices));
    BoundaryIDs[BOUNDARY_LOS_SANTOS] = CreateBoundaries(LosSantosVertices, sizeof(LosSantosVertices));
    if (BoundaryIDs[BOUNDARY_LOS_SANTOS] == B_NONE)
    {
        printf("[BOUNDARIES ERROR] Failed to create Los Santos boundary (points: %d, min: 6)", sizeof(LosSantosVertices));
    }
    else
    {
        printf("[BOUNDARIES] Created Los Santos boundary with ID %d", BoundaryIDs[BOUNDARY_LOS_SANTOS]);
    }
    
    // San Fierro: 9 vertices = 18 elementos
    printf("[BOUNDARIES DEBUG] Creating San Fierro boundary, points = %d", sizeof(SanFierroVertices));
    BoundaryIDs[BOUNDARY_SAN_FIERRO] = CreateBoundaries(SanFierroVertices, sizeof(SanFierroVertices));
    if (BoundaryIDs[BOUNDARY_SAN_FIERRO] == B_NONE)
    {
        printf("[BOUNDARIES ERROR] Failed to create San Fierro boundary (points: %d, min: 6)", sizeof(SanFierroVertices));
    }
    else
    {
        printf("[BOUNDARIES] Created San Fierro boundary with ID %d", BoundaryIDs[BOUNDARY_SAN_FIERRO]);
    }
    
    // Las Venturas: 6 vertices = 12 elementos
    printf("[BOUNDARIES DEBUG] Creating Las Venturas boundary, points = %d", sizeof(LasVenturasVertices));
    BoundaryIDs[BOUNDARY_LAS_VENTURAS] = CreateBoundaries(LasVenturasVertices, sizeof(LasVenturasVertices));
    if (BoundaryIDs[BOUNDARY_LAS_VENTURAS] == B_NONE)
    {
        printf("[BOUNDARIES ERROR] Failed to create Las Venturas boundary (points: %d, min: 6)", sizeof(LasVenturasVertices));
    }
    else
    {
        printf("[BOUNDARIES] Created Las Venturas boundary with ID %d", BoundaryIDs[BOUNDARY_LAS_VENTURAS]);
    }
    
    // Tierra Robada: 8 vertices = 16 elementos
    printf("[BOUNDARIES DEBUG] Creating Tierra Robada boundary, points = %d", sizeof(TierraRobadaVertices));
    BoundaryIDs[BOUNDARY_TIERRA_ROBADA] = CreateBoundaries(TierraRobadaVertices, sizeof(TierraRobadaVertices));
    if (BoundaryIDs[BOUNDARY_TIERRA_ROBADA] == B_NONE)
    {
        printf("[BOUNDARIES ERROR] Failed to create Tierra Robada boundary (points: %d, min: 6)", sizeof(TierraRobadaVertices));
    }
    else
    {
        printf("[BOUNDARIES] Created Tierra Robada boundary with ID %d", BoundaryIDs[BOUNDARY_TIERRA_ROBADA]);
    }
    
    // Red Country: 13 vertices = 26 elementos
    printf("[BOUNDARIES DEBUG] Creating Red Country boundary, points = %d", sizeof(RedCountryVertices));
    BoundaryIDs[BOUNDARY_RED_COUNTRY] = CreateBoundaries(RedCountryVertices, sizeof(RedCountryVertices));
    if (BoundaryIDs[BOUNDARY_RED_COUNTRY] == B_NONE)
    {
        printf("[BOUNDARIES ERROR] Failed to create Red Country boundary (points: %d, min: 6)", sizeof(RedCountryVertices));
    }
    else
    {
        printf("[BOUNDARIES] Created Red Country boundary with ID %d", BoundaryIDs[BOUNDARY_RED_COUNTRY]);
    }
    
    LoadBoundaryState();
    return 1;
}

stock IsBoundaryStateReady()
{
    return _:BoundaryStateReady;
}

stock LoadBoundaryState()
{
    yield 1;
    await mysql_aquery(Connection,
        "SELECT active_boundary_id, TIMESTAMPDIFF(SECOND, boundary_started_at, NOW()) AS elapsed \
         FROM server_state WHERE id = 1 LIMIT 1");

    new savedBoundaryID = BOUNDARY_LOS_SANTOS;
    new elapsed = 0;

    if (cache_num_rows())
    {
        cache_get_value_name_int(0, "active_boundary_id", savedBoundaryID);
        cache_get_value_name_int(0, "elapsed", elapsed);
        if (elapsed < 0)
        {
            elapsed = 0;
        }
    }
    else
    {
        mysql_tquery(Connection,
            "INSERT INTO server_state (id, active_boundary_id, boundary_started_at) VALUES (1, 0, NOW())");
        printf("[BOUNDARIES] created default server_state row (los santos)");
    }

    if (savedBoundaryID < 0 || savedBoundaryID >= MAX_BOUNDARIES)
    {
        savedBoundaryID = BOUNDARY_LOS_SANTOS;
    }

    new rotations = 0;
    new remainder = 0;
    if (elapsed >= BOUNDARY_ROTATION_SECONDS)
    {
        rotations = elapsed / BOUNDARY_ROTATION_SECONDS;
        remainder = elapsed % BOUNDARY_ROTATION_SECONDS;
    }
    else
    {
        remainder = elapsed;
    }

    ActiveBoundaryID = (savedBoundaryID + rotations) % MAX_BOUNDARIES;
    BoundaryRotationRemainderSeconds = remainder;
    BoundaryStateLoadedTick = GetTickCount();

    if (rotations > 0)
    {
        printf("[BOUNDARIES] catch-up: advanced %d rotation(s) while offline. active: %s",
            rotations, BoundaryNames[ActiveBoundaryID]);
    }

    mysql_format(Connection, szQuery, sizeof(szQuery),
        "UPDATE server_state SET active_boundary_id = %d, \
         boundary_started_at = DATE_SUB(NOW(), INTERVAL %d SECOND) WHERE id = 1",
        ActiveBoundaryID, remainder);
    mysql_tquery(Connection, szQuery);

    Maps_OnCountyChange(ActiveBoundaryID);

    for (new i = 0; i < MAX_PLAYERS; i++)
    {
        if (IsPlayerConnected(i))
        {
            AssignBoundaries(i, BoundaryIDs[ActiveBoundaryID]);
        }
    }

    ScheduleBoundaryRotation(remainder);

    BoundaryStateReady = true;

    printf("[BOUNDARIES] state restored. active: %s (id: %d), elapsed: %ds, next rotation in %ds",
        BoundaryNames[ActiveBoundaryID], ActiveBoundaryID, remainder,
        BOUNDARY_ROTATION_SECONDS - remainder);

    return 1;
}

stock SaveBoundaryState()
{
    new elapsedSinceLoad = (GetTickCount() - BoundaryStateLoadedTick) / 1000;
    new remainder = BoundaryRotationRemainderSeconds + elapsedSinceLoad;
    remainder %= BOUNDARY_ROTATION_SECONDS;

    mysql_format(Connection, szQuery, sizeof(szQuery),
        "UPDATE server_state SET active_boundary_id = %d, \
         boundary_started_at = DATE_SUB(NOW(), INTERVAL %d SECOND) WHERE id = 1",
        ActiveBoundaryID, remainder);
    mysql_tquery(Connection, szQuery);
    return 1;
}

stock ScheduleBoundaryRotation(remainder_seconds)
{
    if (RotationTimer != -1)
    {
        KillTimer(RotationTimer);
        RotationTimer = -1;
    }

    if (remainder_seconds <= 0 || remainder_seconds >= BOUNDARY_ROTATION_SECONDS)
    {
        RotationTimer = SetTimer("OnBoundaryRotation", BOUNDARY_ROTATION_TIME, true);
        return 1;
    }

    new delayMs = (BOUNDARY_ROTATION_SECONDS - remainder_seconds) * 1000;
    RotationTimer = SetTimer("OnBoundaryRotationKickoff", delayMs, false);
    return 1;
}

forward OnBoundaryRotationKickoff();
public OnBoundaryRotationKickoff()
{
    DoBoundaryRotation();
    RotationTimer = SetTimer("OnBoundaryRotation", BOUNDARY_ROTATION_TIME, true);
    return 1;
}

stock GetBoundaryTimeRemaining(&hours, &minutes)
{
    new elapsedSinceLoad = (GetTickCount() - BoundaryStateLoadedTick) / 1000;
    new totalElapsed = BoundaryRotationRemainderSeconds + elapsedSinceLoad;
    new remaining = BOUNDARY_ROTATION_SECONDS - (totalElapsed % BOUNDARY_ROTATION_SECONDS);
    if (remaining <= 0 || remaining > BOUNDARY_ROTATION_SECONDS)
    {
        remaining = BOUNDARY_ROTATION_SECONDS;
    }
    hours = remaining / 3600;
    minutes = (remaining % 3600) / 60;
    return remaining;
}

stock DoBoundaryRotation()
{
    if (gBoundaryStoryHold)
        return 0;

    new previousBoundaryID = ActiveBoundaryID;

    ActiveBoundaryID = (ActiveBoundaryID + 1) % MAX_BOUNDARIES;
    BoundaryRotationRemainderSeconds = 0;
    BoundaryStateLoadedTick = GetTickCount();

    SaveBoundaryState();

    RemoveAllBoundaries();
    Maps_OnCountyChange(ActiveBoundaryID);
    SetTimer("SpawnAllPlayersForActiveBoundary", 200, false);
    SetTimer("UpdateBoundariesAfterTeleport", 1500, false);
    ReloadZonesForActiveBoundary(previousBoundaryID);
    ReloadPickupsForActiveBoundary();

    format(szString, sizeof(szString), "Boundary rotated to: %s", BoundaryNames[ActiveBoundaryID]);
    SendClientMessageToAll(COLOR_GREEN, szString);

    printf("[BOUNDARIES] Rotated to boundary: %s (ID: %d)", BoundaryNames[ActiveBoundaryID], ActiveBoundaryID);
    return 1;
}

// forward declaration for GetNoClanSpawnForBoundary
forward GetNoClanSpawnForBoundary(boundaryID, &Float:x, &Float:y, &Float:z, &Float:angle);

// spawn all players with new boundary spawn
forward SpawnAllPlayersForActiveBoundary();
public SpawnAllPlayersForActiveBoundary()
{
    for (new i = 0; i < MAX_PLAYERS; i++)
    {
        if (!IsPlayerConnected(i) || !Player[i][Logged])
        {
            continue;
        }
        
        if (PlayerClan[i][ClanID] > 0)
        {
            if (RandomMode[i])
            {
                // player is in random mode: update spawn info only (no teleport, no boundaries)
                // this ensures they spawn at the new boundary location if they die
                LoadClanSpawnForBoundaryForRandomMode(i, PlayerClan[i][ClanID]);
            }
            else
            {
                // normal player: load spawn and teleport
                LoadClanSpawnForBoundaryAsync(i, PlayerClan[i][ClanID]);
            }
        }
        else
        {
            // player without clan: update spawn to new boundary spawn
            new activeBoundaryID = GetActiveBoundaryID();
            new Float:spawnX, Float:spawnY, Float:spawnZ, Float:spawnAngle;
            GetNoClanSpawnForBoundary(activeBoundaryID, spawnX, spawnY, spawnZ, spawnAngle);
            
            // update spawn info
            SetSpawnInfo(i, 0, Player[i][Skin], spawnX, spawnY, spawnZ, spawnAngle);
            
            // check if player is already spawned (not spectating)
            new PLAYER_STATE:playerState = GetPlayerState(i);
            if (playerState != PLAYER_STATE_SPECTATING && playerState != PLAYER_STATE_NONE)
            {
                // player is already spawned, teleport them to new location
                SetPlayerPos(i, spawnX, spawnY, spawnZ);
                SetPlayerFacingAngle(i, spawnAngle);
                SetPlayerInterior(i, 0);
                SetPlayerVirtualWorld(i, 0);
            }
        }
    }
    return 1;
}

// forward declaration for ReloadZonesForActiveBoundary
forward ReloadZonesForActiveBoundary(previousBoundaryID);
// forward declaration for ReloadPickupsForActiveBoundary
forward ReloadPickupsForActiveBoundary();

// rotate to next boundary (repeating timer)
public OnBoundaryRotation()
{
    DoBoundaryRotation();
    return 1;
}

// remove boundaries from all players
stock RemoveAllBoundaries()
{
    for (new i = 0; i < MAX_PLAYERS; i++)
    {
        if (IsPlayerConnected(i) && !RandomMode[i] && Player[i][Logged])
        {
            RemoveBoundaries(i);
        }
    }
    printf("[BOUNDARIES] Removed boundaries from all players");
    return 1;
}

forward UpdateBoundariesAfterTeleport();
public UpdateBoundariesAfterTeleport()
{
    // update boundaries for all connected players AFTER they've been teleported
    for (new i = 0; i < MAX_PLAYERS; i++)
    {
        if (IsPlayerConnected(i) && !RandomMode[i] && Player[i][Logged])
        {
            AssignBoundaries(i, BoundaryIDs[ActiveBoundaryID]);
        }
    }
    printf("[BOUNDARIES] Assigned new boundaries to all players");
    return 1;
}

// get current active boundary ID
stock GetActiveBoundaryID()
{
    return ActiveBoundaryID;
}

// assign boundaries to player based on active boundary (for use from other modules)
stock AssignBoundariesFromActiveBoundary(playerid)
{
    if (ActiveBoundaryID >= 0 && BoundaryIDs[ActiveBoundaryID] != B_NONE)
    {
        AssignBoundaries(playerid, BoundaryIDs[ActiveBoundaryID]);
    }
}

// change active boundary manually
stock ChangeActiveBoundary(newBoundaryID)
{
    if (newBoundaryID < 0 || newBoundaryID >= MAX_BOUNDARIES)
    {
        return 0;
    }
    
    if (BoundaryIDs[newBoundaryID] == B_NONE)
    {
        return 0;
    }
    
    // save previous boundary before changing
    new previousBoundaryID = ActiveBoundaryID;
    
    ActiveBoundaryID = newBoundaryID;
    BoundaryRotationRemainderSeconds = 0;
    BoundaryStateLoadedTick = GetTickCount();

    SaveBoundaryState();
    ScheduleBoundaryRotation(0);

    // STEP 1: Remove boundaries from all players first
    RemoveAllBoundaries();

    // load the new county's maps before anyone is teleported there
    Maps_OnCountyChange(ActiveBoundaryID);

    // STEP 2: Spawn/teleport all players to new boundary spawn (after removing boundaries)
    SetTimer("SpawnAllPlayersForActiveBoundary", 200, false);
    
    // STEP 3: Wait for players to be teleported, then assign new boundaries
    SetTimer("UpdateBoundariesAfterTeleport", 1500, false);
    
    // reload zones for new boundary (pass previous boundary to reset clan_id)
    ReloadZonesForActiveBoundary(previousBoundaryID);
    
    // reload pickups for new boundary
    ReloadPickupsForActiveBoundary();
    
    // send message to all players
    format(szString, sizeof(szString), "Boundary cambiado a: %s", BoundaryNames[ActiveBoundaryID]);
    SendClientMessageToAll(COLOR_GREEN, szString);
    
    printf("[BOUNDARIES] Boundary cambiado manualmente a: %s (ID: %d)", BoundaryNames[ActiveBoundaryID], ActiveBoundaryID);
    
    return 1;
}

CMD:condadoinfo(playerid, params[])
{
    if (!BoundaryStateReady)
    {
        return SendWZMessage(playerid, COLOR_CRIMSON, "El estado del condado aun se esta cargando.");
    }

    new hours, minutes;
    GetBoundaryTimeRemaining(hours, minutes);

    format(szString, sizeof(szString),
        "Condado activo: %s | Siguiente rotacion en %d h %d min",
        BoundaryNames[ActiveBoundaryID], hours, minutes);
    SendWZMessage(playerid, COLOR_GREEN, szString);
    return 1;
}

// command to change boundary
CMD:cambiarcondado(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3) return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes permisos para usar este comando.");

    yield 1;
    new str[512];
    format(str, sizeof(str),
        "Los Santos\nSan Fierro\nLas Venturas\nRed Country\nTierra Robada\nModo Random (Condado aleatorio)\nEliminar Boundaries (Eventos)");

    new listitem, inputtext[128];
    if (!AwaitDialog(playerid, DIALOG_STYLE_LIST,
        "Cambiar Condado",
        str,
        "Seleccionar", "Cancelar",
        listitem, inputtext))
        return 1;
    if (!IsPlayerConnected(playerid))
        return 1;

    if (Player[playerid][AdminLevel] < 3)
    {
        return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes permisos para usar este comando.");
    }

    switch(listitem)
    {
        case 0: // Los Santos
        {
            if (ChangeActiveBoundary(BOUNDARY_LOS_SANTOS))
            {
                SendWZMessage(playerid, COLOR_GREEN, "Boundary cambiado a: Los Santos");
            }
            else
            {
                SendWZMessage(playerid, COLOR_CRIMSON, "Error al cambiar boundary a Los Santos");
            }
        }
        case 1: // San Fierro
        {
            if (ChangeActiveBoundary(BOUNDARY_SAN_FIERRO))
            {
                SendWZMessage(playerid, COLOR_GREEN, "Boundary cambiado a: San Fierro");
            }
            else
            {
                SendWZMessage(playerid, COLOR_CRIMSON, "Error al cambiar boundary a San Fierro");
            }
        }
        case 2: // Las Venturas
        {
            if (ChangeActiveBoundary(BOUNDARY_LAS_VENTURAS))
            {
                SendWZMessage(playerid, COLOR_GREEN, "Boundary cambiado a: Las Venturas");
            }
            else
            {
                SendWZMessage(playerid, COLOR_CRIMSON, "Error al cambiar boundary a Las Venturas");
            }
        }
        case 3: // Red Country
        {
            if (ChangeActiveBoundary(BOUNDARY_RED_COUNTRY))
            {
                SendWZMessage(playerid, COLOR_GREEN, "Boundary cambiado a: Red Country");
            }
            else
            {
                SendWZMessage(playerid, COLOR_CRIMSON, "Error al cambiar boundary a Red Country");
            }
        }
        case 4: // Tierra Robada
        {
            if (ChangeActiveBoundary(BOUNDARY_TIERRA_ROBADA))
            {
                SendWZMessage(playerid, COLOR_GREEN, "Boundary cambiado a: Tierra Robada");
            }
            else
            {
                SendWZMessage(playerid, COLOR_CRIMSON, "Error al cambiar boundary a Tierra Robada");
            }
        }
        case 5: // Modo Random (Seleccionar condado aleatorio)
        {
            // select random boundary different from current one
            new randomBoundaryID;
            do
            {
                randomBoundaryID = random(MAX_BOUNDARIES);
            }
            while (randomBoundaryID == ActiveBoundaryID);
            
            if (ChangeActiveBoundary(randomBoundaryID))
            {
                format(szString, sizeof(szString), "Condado seleccionado aleatoriamente: %s", BoundaryNames[randomBoundaryID]);
                SendWZMessage(playerid, COLOR_GREEN, szString);
            }
            else
            {
                SendWZMessage(playerid, COLOR_CRIMSON, "Error al seleccionar condado aleatorio");
            }
        }
        case 6: // Eliminar Boundaries (Eventos)
        {
            // remove boundaries from all players
            for (new i = 0; i < MAX_PLAYERS; i++)
            {
                if (IsPlayerConnected(i))
                {
                    RemoveBoundaries(i);
                }
            }
            
            SendWZMessage(playerid, COLOR_GREEN, "Boundaries eliminados para todos los jugadores (Modo Evento)");
            SendClientMessageToAll(COLOR_GREEN, "Los boundaries han sido eliminados - Modo Evento activado");
        }
    }
    
    return 1;
}

// get boundary name
stock GetBoundaryName(boundary_id, name[], size = sizeof(name))
{
    if (boundary_id >= 0 && boundary_id < MAX_BOUNDARIES)
    {
        format(name, size, "%s", BoundaryNames[boundary_id]);
        return 1;
    }
    return 0;
}

// get clan spawn for active boundary (synchronous - use with caution)
// prefer LoadClanSpawnForBoundaryAsync for async operations
stock GetClanSpawnForActiveBoundary(clan_id, &Float:x, &Float:y, &Float:z, &Float:angle)
{
    // this function is kept for compatibility but should use async version
    // for now, return 0 and let async version handle it
    return 0;
}

stock LoadClanSpawnForBoundaryAsync(playerid, clan_id)
{
    yield 1;
    mysql_format(Connection, szQuery, sizeof(szQuery),
        "SELECT x, y, z, angle FROM clan_spawns WHERE clan_id = %d AND boundary_id = %d LIMIT 1",
        clan_id, ActiveBoundaryID);

    await mysql_aquery(Connection, szQuery);
    if (!IsPlayerConnected(playerid))
        return 1;

    new Float:x, Float:y, Float:z, Float:angle;
    new activeBoundaryID = GetActiveBoundaryID();

    if (cache_num_rows())
    {
        cache_get_value_name_float(0, "x", x);
        cache_get_value_name_float(0, "y", y);
        cache_get_value_name_float(0, "z", z);
        cache_get_value_name_float(0, "angle", angle);

        PlayerClan[playerid][ClanSpawnX] = x;
        PlayerClan[playerid][ClanSpawnY] = y;
        PlayerClan[playerid][ClanSpawnZ] = z;
        PlayerClan[playerid][ClanSpawnA] = angle;

        printf("[BOUNDARIES] using clan_spawns for player %d clan %d boundary %d (%.2f, %.2f, %.2f, %.2f)",
            playerid, clan_id, activeBoundaryID, x, y, z, angle);
    }
    else if (PlayerClan[playerid][ClanSpawnX] != 0.0 || PlayerClan[playerid][ClanSpawnY] != 0.0)
    {
        x = PlayerClan[playerid][ClanSpawnX];
        y = PlayerClan[playerid][ClanSpawnY];
        z = PlayerClan[playerid][ClanSpawnZ];
        angle = PlayerClan[playerid][ClanSpawnA];

        printf("[BOUNDARIES] using clans fallback for player %d clan %d boundary %d (%.2f, %.2f, %.2f, %.2f)",
            playerid, clan_id, activeBoundaryID, x, y, z, angle);
    }
    else
    {
        mysql_format(Connection, szQuery, sizeof(szQuery),
            "SELECT spawn_x, spawn_y, spawn_z, spawn_angle FROM clans WHERE id = %d LIMIT 1",
            clan_id);

        await mysql_aquery(Connection, szQuery);
        if (!IsPlayerConnected(playerid))
            return 1;

        if (!cache_num_rows())
        {
            printf("[BOUNDARIES] no fallback spawn found for clan %d", clan_id);
            return 0;
        }

        cache_get_value_name_float(0, "spawn_x", x);
        cache_get_value_name_float(0, "spawn_y", y);
        cache_get_value_name_float(0, "spawn_z", z);
        cache_get_value_name_float(0, "spawn_angle", angle);

        PlayerClan[playerid][ClanSpawnX] = x;
        PlayerClan[playerid][ClanSpawnY] = y;
        PlayerClan[playerid][ClanSpawnZ] = z;
        PlayerClan[playerid][ClanSpawnA] = angle;

        printf("[BOUNDARIES] loaded clans fallback for player %d clan %d (%.2f, %.2f, %.2f, %.2f)",
            playerid, clan_id, x, y, z, angle);
    }

    SpawnPlayerAtNewBoundary(playerid, x, y, z, angle);
    return 1;
}

stock LoadClanSpawnForBoundaryForRandomMode(playerid, clan_id)
{
    yield 1;
    mysql_format(Connection, szQuery, sizeof(szQuery),
        "SELECT x, y, z, angle FROM clan_spawns WHERE clan_id = %d AND boundary_id = %d LIMIT 1",
        clan_id, ActiveBoundaryID);

    await mysql_aquery(Connection, szQuery);
    if (!IsPlayerConnected(playerid))
        return 1;

    new Float:x, Float:y, Float:z, Float:angle;
    new activeBoundaryID = GetActiveBoundaryID();

    if (cache_num_rows())
    {
        cache_get_value_name_float(0, "x", x);
        cache_get_value_name_float(0, "y", y);
        cache_get_value_name_float(0, "z", z);
        cache_get_value_name_float(0, "angle", angle);

        printf("[BOUNDARIES RANDOM] loaded clan_spawns for player %d clan %d boundary %d (%.2f, %.2f, %.2f, %.2f)",
            playerid, clan_id, activeBoundaryID, x, y, z, angle);
    }
    else if (PlayerClan[playerid][ClanSpawnX] != 0.0 || PlayerClan[playerid][ClanSpawnY] != 0.0)
    {
        x = PlayerClan[playerid][ClanSpawnX];
        y = PlayerClan[playerid][ClanSpawnY];
        z = PlayerClan[playerid][ClanSpawnZ];
        angle = PlayerClan[playerid][ClanSpawnA];

        printf("[BOUNDARIES RANDOM] using fallback for player %d clan %d boundary %d (%.2f, %.2f, %.2f, %.2f)",
            playerid, clan_id, activeBoundaryID, x, y, z, angle);
    }
    else
    {
        mysql_format(Connection, szQuery, sizeof(szQuery),
            "SELECT spawn_x, spawn_y, spawn_z, spawn_angle FROM clans WHERE id = %d LIMIT 1",
            clan_id);

        await mysql_aquery(Connection, szQuery);
        if (!IsPlayerConnected(playerid))
            return 1;

        if (!cache_num_rows())
        {
            printf("[BOUNDARIES RANDOM] no fallback spawn found for clan %d", clan_id);
            return 0;
        }

        cache_get_value_name_float(0, "spawn_x", x);
        cache_get_value_name_float(0, "spawn_y", y);
        cache_get_value_name_float(0, "spawn_z", z);
        cache_get_value_name_float(0, "spawn_angle", angle);

        printf("[BOUNDARIES RANDOM] loaded clans fallback for player %d clan %d (%.2f, %.2f, %.2f, %.2f)",
            playerid, clan_id, x, y, z, angle);
    }

    PlayerClan[playerid][ClanSpawnX] = x;
    PlayerClan[playerid][ClanSpawnY] = y;
    PlayerClan[playerid][ClanSpawnZ] = z;
    PlayerClan[playerid][ClanSpawnA] = angle;

    SetSpawnInfo(playerid, 0, Player[playerid][Skin], x, y, z, angle);

    printf("[BOUNDARIES RANDOM] updated spawn info (no teleport) for player %d", playerid);
    return 1;
}

// spawn player at new boundary location
stock SpawnPlayerAtNewBoundary(playerid, Float:x, Float:y, Float:z, Float:angle)
{
    new skin = Player[playerid][Skin];
    
    // set spawn info for next spawn
    SetSpawnInfo(playerid, 0, skin, x, y, z, angle);
    
    // check if player is already spawned (not spectating)
    new PLAYER_STATE:playerState = GetPlayerState(playerid);
    if (playerState != PLAYER_STATE_SPECTATING && playerState != PLAYER_STATE_NONE)
    {
        // player is already spawned, teleport them to new location
        SetPlayerPos(playerid, x, y, z);
        SetPlayerFacingAngle(playerid, angle);
        SetPlayerInterior(playerid, 0);
        SetPlayerVirtualWorld(playerid, 0);
        
        printf("[BOUNDARIES] Teleported player %d to new boundary spawn: (%.2f, %.2f, %.2f, %.2f)",
            playerid, x, y, z, angle);
    }
    else
    {
        // player not spawned yet, check if this is initial load
        // if player has clan data loaded, spawn them now
        if (PlayerClan[playerid][ClanID] > 0 && Player[playerid][Logged])
        {
            GivePlayerMoney(playerid, Player[playerid][Money]);
            SetPlayerScore(playerid, Player[playerid][Score]);

            SetPlayerColor(playerid, PlayerClan[playerid][ClanColor]);
            UpdatePlayerMarkers(playerid);
            StopAudioStreamForPlayer(playerid);
            Streamer_ToggleCameraUpdate(playerid, false);

            TogglePlayerSpectating(playerid, false);
            TogglePlayerControllable(playerid, true);
            TextDrawHideForPlayer(playerid, black_screen);

            // sync winter effects when player spawns with clan
            SyncPlayerWinterEffects(playerid);
        }
        
        printf("[BOUNDARIES] Spawn info set for player %d (not spawned yet): (%.2f, %.2f, %.2f, %.2f)",
            playerid, x, y, z, angle);
    }
    
    return 1;
}

hook OnGameModeInit()
{
    // initialize boundaries system after InitBoundaries() is called
    SetTimer("InitBoundariesSystem", 1000, false);
    return 1;
}

hook OnGameModeExit()
{
    if (BoundaryStateReady)
    {
        SaveBoundaryState();
    }
    if (RotationTimer != -1)
    {
        KillTimer(RotationTimer);
        RotationTimer = -1;
    }
    return 1;
}

hook OnPlayerConnect(playerid)
{
    // Don't assign boundaries during login - wait until player is logged in
    // Boundaries will be assigned in AssignBoundariesAfterLogin()
    return 1;
}

// forward declaration for ShowZonesToPlayer
forward ShowZonesToPlayer(playerid);

// assign boundaries to player after they complete login
stock AssignBoundariesAfterLogin(playerid)
{
    if (gBoundaryStoryHold)
    {
        CallLocalFunction("Story_OnPlayerReady", "i", playerid);
        return 1;
    }
    // only assign boundaries if player is logged in and not in random mode
    if (Player[playerid][Logged] && !RandomMode[playerid] && ActiveBoundaryID >= 0 && BoundaryIDs[ActiveBoundaryID] != B_NONE)
    {
        AssignBoundaries(playerid, BoundaryIDs[ActiveBoundaryID]);
        printf("[BOUNDARIES] Assigned boundaries to player %d after login", playerid);
        
        // Show zones and icons after boundaries are assigned
        SetTimerEx("ShowZonesToPlayer", 1000, false, "i", playerid);
    }
    return 1;
}

// OnPlayerUpdate is handled in gm.pwn after including boundaries.inc

// Pause the 6h county rotation for a story fight and keep the time that was left.
stock Boundary_HoldForStory()
{
    if (gBoundaryStoryHold)
        return 0;

    new hours, minutes;
    gBoundaryHoldRemaining = GetBoundaryTimeRemaining(hours, minutes);
    gBoundaryStoryHold = true;
    if (RotationTimer != -1)
    {
        KillTimer(RotationTimer);
        RotationTimer = -1;
    }
    RemoveAllBoundaries();
    printf("[boundaries] rotation held, %d seconds left", gBoundaryHoldRemaining);
    return 1;
}

stock Boundary_ReleaseForStory()
{
    if (!gBoundaryStoryHold)
        return 0;

    gBoundaryStoryHold = false;
    new wait = gBoundaryHoldRemaining;
    if (wait < 5)
        wait = 5;
    RotationTimer = SetTimer("OnBoundaryRotationKickoff", wait * 1000, false);
    printf("[boundaries] rotation resumes in %d seconds", wait);
    return 1;
}

