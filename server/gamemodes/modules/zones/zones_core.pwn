#include <pp-hooks>

// forward declaration for GetActiveBoundaryID from boundaries.pwn (included after zones.pwn)
forward GetActiveBoundaryID();
forward IsBoundaryStateReady();
forward AwardLifetimeCapture(playerid);

#define MAX_ZONES           100
#define ZCAP_MIN_PLAYERS    2
#define ZCAP_MIN_ONLINE     10
#define ZCAP_TIME_MS        120000
#define SUPPLY_COOLDOWN_NORMAL    300000  // 5 minutes for non-VIP
#define SUPPLY_COOLDOWN_VIP       120000  // 2 minutes for VIP
#define MONEY_ZONE_CAPTURE        500

enum ZoneType
{
    ZONE_TYPE_NONE,
    ZONE_TYPE_NORMAL,
    ZONE_TYPE_MEDKIT,  // 22
    ZONE_TYPE_AMMO, // 6
    ZONE_TYPE_VEHICLE, // 55
}

enum E_ZONE_DATA
{
    ID,                   // id de MySQL
    Float:MinX,
    Float:MinY,
    Float:MaxX,
    Float:MaxY,
    ClanID,
    Color,
    ZoneType:Type,
    GangZone:GZID,        // ? ahora este indice es estable
    Name[32],              // ? al final, ya no rompe offsets
    Capturing,          // 0/1  hay captura en curso?
    CaptureClan,        // id del clan que intenta capturar
    CaptureTimer,       // id del timer de fin
    FlashVisible,
    MapIconID,            // map icon ID (1-99 to avoid conflict with marker.pwn which uses 0)
    CaptureTime,          // capture time in milliseconds
    BoundaryID,            // boundary_id (condado) al que pertenece la zona
    CaptureStartTime,     // tick count when capture started
    CaptureBaseTime,      // base capture time in ms (without bonus)
    CaptureLastPlayerCount // last player count (to detect changes)
}

new TempZone[MAX_PLAYERS][E_ZONE_DATA];
new ZoneData[MAX_ZONES][E_ZONE_DATA];
new bool:gZonesStoryHidden = false;
new selectedZone[MAX_PLAYERS];
new totalZones = 0;

// Live markers during an active capture. Cleared on finish/cancel/disconnect.
// Credit is awarded only to players still finishing the capture (see RecordZoneCapture).
new bool:ZoneCaptureParticipant[MAX_ZONES][MAX_PLAYERS];
new ZoneCaptureParticipantDb[MAX_ZONES][MAX_PLAYERS];

stock ClearZoneCaptureParticipants(zone)
{
    if (zone < 0 || zone >= MAX_ZONES)
        return 0;

    for (new i = 0; i < MAX_PLAYERS; i++)
    {
        ZoneCaptureParticipant[zone][i] = false;
        ZoneCaptureParticipantDb[zone][i] = 0;
    }
    return 1;
}

stock ClearPlayerCaptureParticipation(playerid)
{
    if (playerid < 0 || playerid >= MAX_PLAYERS)
        return 0;

    for (new zone = 0; zone < MAX_ZONES; zone++)
    {
        ZoneCaptureParticipant[zone][playerid] = false;
        ZoneCaptureParticipantDb[zone][playerid] = 0;
    }
    return 1;
}

stock MarkZoneCaptureParticipant(zone, playerid)
{
    if (zone < 0 || zone >= MAX_ZONES)
        return 0;
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged])
        return 0;
    if (Player[playerid][ID] <= 0)
        return 0;

    ZoneCaptureParticipant[zone][playerid] = true;
    ZoneCaptureParticipantDb[zone][playerid] = Player[playerid][ID];
    return 1;
}

stock MarkCurrentCaptureContributors(zone)
{
    if (zone < 0 || zone >= MAX_ZONES || !ZoneData[zone][Capturing])
        return 0;

    foreach (new id : Player)
    {
        if (IsPlayerInGangZone(id, zone) &&
            PlayerClan[id][ClanID] == ZoneData[zone][CaptureClan] &&
            !IsPlayerInAnyVehicle(id) &&
            GetPlayerHealth(id) > 0.0)
        {
            MarkZoneCaptureParticipant(zone, id);
        }
    }
    return 1;
}

stock bool:IsZoneCaptureFinisher(zone, playerid)
{
    if (zone < 0 || zone >= MAX_ZONES)
        return false;
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged])
        return false;
    if (Player[playerid][ID] <= 0)
        return false;
    if (PlayerClan[playerid][ClanID] != ZoneData[zone][CaptureClan])
        return false;
    if (!IsPlayerInGangZone(playerid, zone))
        return false;
    if (IsPlayerInAnyVehicle(playerid))
        return false;
    if (GetPlayerHealth(playerid) <= 0.0)
        return false;
    return true;
}

// Award + history only for players still capturing at finish time.
stock RecordZoneCapture(zone, previous_clan_id)
{
    if (zone < 0 || zone >= MAX_ZONES)
        return 0;

    new zoneDbId = ZoneData[zone][ID];
    new clanId = ZoneData[zone][CaptureClan];
    new zoneName[32];
    format(zoneName, sizeof zoneName, "%s", ZoneData[zone][Name]);

    foreach (new playerid : Player)
    {
        if (!IsZoneCaptureFinisher(zone, playerid))
            continue;

        AwardLifetimeCapture(playerid);
        Economy_GiveMoney(playerid, MONEY_ZONE_CAPTURE);
        format(szString, sizeof szString, "+$%d por capturar %s.", MONEY_ZONE_CAPTURE, zoneName);
        SendWZMessage(playerid, COLOR_GREEN, szString);

        new user_id = Player[playerid][ID];
        if (previous_clan_id > 0)
        {
            mysql_format(Connection, szQuery, sizeof(szQuery),
                         "INSERT INTO zone_captures (user_id, zone_id, zone_name, clan_id, previous_clan_id) \
                          VALUES (%d, %d, '%e', %d, %d)",
                         user_id, zoneDbId, zoneName, clanId, previous_clan_id);
        }
        else
        {
            mysql_format(Connection, szQuery, sizeof(szQuery),
                         "INSERT INTO zone_captures (user_id, zone_id, zone_name, clan_id, previous_clan_id) \
                          VALUES (%d, %d, '%e', %d, NULL)",
                         user_id, zoneDbId, zoneName, clanId);
        }
        mysql_tquery(Connection, szQuery);
    }

    ClearZoneCaptureParticipants(zone);
    return 1;
}

stock AwardCaptureParticipants(zone)
{
    return RecordZoneCapture(zone, 0);
}

stock FindZoneIndexByGangZone(GangZone:gzid)
{
    for (new i = 0; i < totalZones; i++)
    {
        if (ZoneData[i][GZID] == gzid)
            return i;
    }
    return -1;
}

hook OnGameModeInit()
{
    for (new i = 0; i < MAX_ZONES; i++)
    {
        ZoneData[i][GZID] = INVALID_GANG_ZONE;
        ZoneData[i][MapIconID] = -1;
        ZoneData[i][CaptureStartTime] = 0;
        ZoneData[i][CaptureBaseTime] = 0;
        ZoneData[i][CaptureLastPlayerCount] = 0;
        ClearZoneCaptureParticipants(i);
    }

    // Wait a bit for database connection to be ready, then load zones
    SetTimer("LoadZonesFromDatabase", 1000, false);
    
    // Start periodic timer to check capture progress (from zones_capture.pwn)
    SetTimer("CheckCaptureProgress", 1000, true);

    return 1;
}

forward LoadZonesFromDatabase();
public LoadZonesFromDatabase()
{
    if (!IsBoundaryStateReady())
    {
        SetTimer("LoadZonesFromDatabase", 1000, false);
        return 1;
    }

    // Check if connection is valid
    if (Connection == MYSQL_INVALID_HANDLE)
    {
        printf("[ZONES] Error: Handle de conexion invalido, reintentando en 1 segundo...");
        SetTimer("LoadZonesFromDatabase", 1000, false);
        return 1;
    }
    
    new errno = mysql_errno(Connection);
    if (errno != 0)
    {
        new err[128];
        mysql_error(err, sizeof err, Connection);
        printf("[ZONES] Error: Base de datos con error %d: %s, reintentando en 1 segundo...", errno, err);
        SetTimer("LoadZonesFromDatabase", 1000, false);
        return 1;
    }

    printf("[ZONES] Cargando zonas desde la base de datos...");
    printf("[ZONES] Connection handle: %d", _:Connection);
    
    // get active boundary ID to filter zones
    new activeBoundaryID = GetActiveBoundaryID();
    
    format(szQuery, sizeof(szQuery),
        "SELECT z.id, z.name, z.type, z.min_x, z.min_y, z.max_x, z.max_y, z.clan_id, z.boundary_id, z.capture_time, c.color FROM zones z LEFT JOIN clans c ON z.clan_id = c.id WHERE z.boundary_id = %d",
        activeBoundaryID);
    printf("[ZONES] Ejecutando query: %s", szQuery);
    printf("[ZONES] Cargando zonas para boundary_id: %d", activeBoundaryID);

    yield 1;
    await mysql_aquery(Connection, szQuery);
    OnZonesLoaded();
    return 1;
}

forward OnZonesLoaded();
public OnZonesLoaded()
{
    printf("[ZONES] ===== OnZonesLoaded CALLBACK EJECUTADO =====");
    
    new rows = cache_num_rows();
    printf("[ZONES] Filas encontradas en cache: %d", rows);
    
    if (rows == 0)
    {
        printf("[ZONES] No se encontraron zonas en la base de datos.");
        return 1;
    }

    printf("[ZONES] Procesando %d filas de la base de datos", rows);

    new tmpName[32], tmpColor[12];
    new validZones = 0;

    for (new i = 0; i < rows && i < MAX_ZONES; i++)
    {
        // Debug: verificar que el indice sea valido
        printf("[ZONES] Procesando zona %d/%d", i + 1, rows);

        // Limpiar variables temporales
        tmpName[0] = '\0';

        // Inicializar datos por defecto
        ZoneData[i][ID] = 0;
        ZoneData[i][Name][0] = '\0';
        ZoneData[i][ClanID] = 0;
        ZoneData[i][Type] = ZONE_TYPE_NONE;
        ZoneData[i][GZID] = INVALID_GANG_ZONE;
        ZoneData[i][Color] = '\0';
        ZoneData[i][MinX] = 0.0;
        ZoneData[i][MinY] = 0.0;
        ZoneData[i][MaxX] = 0.0;
        ZoneData[i][MaxY] = 0.0;
        ZoneData[i][MapIconID] = -1;
        ZoneData[i][CaptureTime] = ZCAP_TIME_MS;
        ZoneData[i][BoundaryID] = 0;
        ZoneData[i][CaptureStartTime] = 0;
        ZoneData[i][CaptureBaseTime] = 0;
        ZoneData[i][CaptureLastPlayerCount] = 0;

        // Obtener datos de la base de datos con validacion
        if (cache_get_value_name_int(i, "id", ZoneData[i][ID]) == 0)
        {
            printf("[ZONES] Error: No se pudo obtener ID para fila %d", i);
            continue;
        }

        if (cache_get_value_name(i, "name", tmpName, sizeof(tmpName)) == 0)
        {
            printf("[ZONES] Error: No se pudo obtener nombre para fila %d", i);
            continue;
        }

        // Validar que el nombre no este vacio
        if (strlen(tmpName) == 0)
        {
            printf("[ZONES] Error: Nombre vacio para zona ID %d", ZoneData[i][ID]);
            continue;
        }

        format(ZoneData[i][Name], 32, "%s", tmpName);

        // Obtener coordenadas
        cache_get_value_name_float(i, "min_x", ZoneData[i][MinX]);
        cache_get_value_name_float(i, "min_y", ZoneData[i][MinY]);
        cache_get_value_name_float(i, "max_x", ZoneData[i][MaxX]);
        cache_get_value_name_float(i, "max_y", ZoneData[i][MaxY]);

        // Validar coordenadas
        if (ZoneData[i][MinX] >= ZoneData[i][MaxX] || ZoneData[i][MinY] >= ZoneData[i][MaxY])
        {
            printf("[ZONES] Error: Coordenadas invalidas para zona '%s' (%.2f,%.2f) - (%.2f,%.2f)",
                   tmpName, ZoneData[i][MinX], ZoneData[i][MinY], ZoneData[i][MaxX], ZoneData[i][MaxY]);
            continue;
        }

        // Obtener otros datos
        cache_get_value_name_int(i, "clan_id", ZoneData[i][ClanID]);
        cache_get_value_name_int(i, "type", ZoneData[i][Type]);
        cache_get_value_name_int(i, "color", ZoneData[i][Color]);
        cache_get_value_name_int(i, "boundary_id", ZoneData[i][BoundaryID]);
        
        // Debug: log zone type and boundary
        printf("[ZONES DEBUG] Zona '%s' - Type desde BD: %d, BoundaryID: %d", tmpName, _:ZoneData[i][Type], ZoneData[i][BoundaryID]);
        
        // Get capture_time, use default if NULL or 0
        new captureTime = 0;
        cache_get_value_name_int(i, "capture_time", captureTime);
        if (captureTime <= 0)
        {
            captureTime = ZCAP_TIME_MS;
        }
        ZoneData[i][CaptureTime] = captureTime;

        // Crear gang zone
        ZoneData[i][GZID] = GangZoneCreate(
                                ZoneData[i][MinX],
                                ZoneData[i][MinY],
                                ZoneData[i][MaxX],
                                ZoneData[i][MaxY]
                            );

        if (ZoneData[i][GZID] == INVALID_GANG_ZONE)
        {
            printf("[ZONES] Error: No se pudo crear gang zone para '%s'", tmpName);
            continue;
        }

        UseGangZoneCheck(ZoneData[i][GZID], true);

        // Procesar color
        new zoneColor = 0xCCCCCCAA; // Default gray

        cache_get_value_name(i, "color", tmpColor, sizeof(tmpColor));
        if (strlen(tmpColor) > 0 && strfind(tmpColor, "0x") == 0)
        {
            zoneColor = HexToInt(tmpColor);
            printf("[ZONES] Color convertido para zona '%s': %s -> 0x%08x", tmpName, tmpColor, zoneColor);
        }

        ZoneData[i][Color] = zoneColor;

        // Create map icon for this zone (only for non-NONE and non-NORMAL types)
        printf("[ZONES DEBUG] Verificando creacion de icono para '%s' - Type: %d (ZONE_TYPE_NONE=%d, ZONE_TYPE_NORMAL=%d, ZONE_TYPE_MEDKIT=%d, ZONE_TYPE_AMMO=%d, ZONE_TYPE_VEHICLE=%d)", 
               tmpName, _:ZoneData[i][Type], _:ZONE_TYPE_NONE, _:ZONE_TYPE_NORMAL, _:ZONE_TYPE_MEDKIT, _:ZONE_TYPE_AMMO, _:ZONE_TYPE_VEHICLE);
        
        if (ZoneData[i][Type] != ZONE_TYPE_NONE && ZoneData[i][Type] != ZONE_TYPE_NORMAL)
        {
            printf("[ZONES DEBUG] Intentando crear icono para '%s' (Type: %d)", tmpName, _:ZoneData[i][Type]);
            new iconResult = CreateZoneMapIcon(i);
            printf("[ZONES DEBUG] Resultado de CreateZoneMapIcon para '%s': %d", tmpName, iconResult);
        }
        else
        {
            printf("[ZONES DEBUG] NO se crea icono para '%s' porque Type es NONE o NORMAL (Type: %d)", tmpName, _:ZoneData[i][Type]);
        }

        validZones++;
        totalZones++;
        printf("[ZONES] Zona '%s' creada exitosamente - ID: %d, GZID: %d, Type: %d, MapIconID: %d", 
               tmpName, ZoneData[i][ID], ZoneData[i][GZID], _:ZoneData[i][Type], ZoneData[i][MapIconID]);
    }

    printf("[ZONES] Cargadas %d zonas validas de %d filas en la base de datos", validZones, rows);
    
    // Create icons for all loaded zones (even if no players are connected)
    // This ensures icons are ready when players connect later
    for (new i = 0; i < MAX_ZONES; i++)
    {
        if (ZoneData[i][ID] > 0 && ZoneData[i][GZID] != INVALID_GANG_ZONE)
        {
            if (ZoneData[i][Type] != ZONE_TYPE_NONE && ZoneData[i][Type] != ZONE_TYPE_NORMAL)
            {
                if (ZoneData[i][MapIconID] == -1)
                {
                    printf("[ZONES] Creando icono para zona '%s' despues de cargar (no habia jugadores conectados)", ZoneData[i][Name]);
                    CreateZoneMapIcon(i);
                }
            }
        }
    }
    
    // Show zones to all connected players
    new playersShown = 0;
    foreach (new playerid : Player)
    {
        if (IsPlayerConnected(playerid))
        {
            ShowZonesToPlayer(playerid);
            playersShown++;
        }
    }
    
    printf("[ZONES] Zonas mostradas a %d jugadores conectados", playersShown);
    return 1;
}

hook OnPlayerEnterGangZone(playerid, zoneid)
{
    SetPVarInt(playerid, "zone_id", zoneid);

    new zoneIndex = FindZoneIndexByGangZone(GangZone:zoneid);
    if (zoneIndex == -1)
        return 1;

    if (RandomMode[playerid] == false)
    {
        if (!IsPlayerInAnyVehicle(playerid))
        {
            format(szString, sizeof(szString), "Has entrado a la zona %s", ZoneData[zoneIndex][Name]);
            SendClientMessage(playerid, -1, szString);
        }
    }

    return 1;
}

hook OnPlayerLeaveGangZone(playerid, zoneid)
{
    new zoneIndex = FindZoneIndexByGangZone(GangZone:zoneid);
    if (zoneIndex == -1)
        return 1;

    if (RandomMode[playerid] == false)
    {
        if (!IsPlayerInAnyVehicle(playerid))
        {
            format(szString, sizeof(szString), "Has salido de la zona %s", ZoneData[zoneIndex][Name]);
            SendClientMessage(playerid, -1, szString);
        }
    }

    return 1;
}

hook OnPlayerSpawn(playerid)
{
    // Wait a bit for player to fully initialize, then show zones
    SetTimerEx("ShowZonesToPlayer", 500, false, "i", playerid);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    // If zones are already loaded, show them after a short delay
    SetTimerEx("ShowZonesToPlayerDelayed", 2000, false, "i", playerid);
    
    return 1;
}

forward ShowZonesToPlayerDelayed(playerid);
public ShowZonesToPlayerDelayed(playerid)
{
    if (IsPlayerConnected(playerid))
    {
        ShowZonesToPlayer(playerid);
    }
    return 1;
}

// Ground height under each zone's icon (ColAndreas raycast), cached with the
// center it was computed for (admins can move zones): the raycast used to run
// for every icon on every spawn.
new Float:gZoneIconZ[MAX_ZONES];
new Float:gZoneIconAt[MAX_ZONES][2];
new bool:gZoneIconZSet[MAX_ZONES];

forward ShowZonesToPlayer(playerid);
public ShowZonesToPlayer(playerid)
{
    if (gZonesStoryHidden)
        return 0;

    // Validate player is connected
    if (!IsPlayerConnected(playerid))
    {
        printf("[ZONES WARNING] ShowZonesToPlayer llamado para jugador no conectado: %d", playerid);
        return 0;
    }
    
    new activeBoundaryID = GetActiveBoundaryID();

    for (new i = 0; i < MAX_ZONES; i++)
    {
        // Validate zone index and zone data
        if (i < 0 || i >= MAX_ZONES)
        {
            printf("[ZONES ERROR] Indice de zona invalido: %d (MAX_ZONES: %d)", i, MAX_ZONES);
            continue;
        }
        
        // only show zones that belong to the active boundary
        if (ZoneData[i][GZID] != INVALID_GANG_ZONE && ZoneData[i][BoundaryID] == activeBoundaryID)
        {
            GangZoneShowForPlayer(playerid, ZoneData[i][GZID], ZoneData[i][Color]);
            
            // Show map icon for this zone if it exists and is valid type
            if (ZoneData[i][Type] != ZONE_TYPE_NONE && ZoneData[i][Type] != ZONE_TYPE_NORMAL)
            {
                // If icon doesn't exist yet, create it
                if (ZoneData[i][MapIconID] == -1)
                {
                    printf("[ZONES] Creando icono para zona '%s' en ShowZonesToPlayer para jugador %d", ZoneData[i][Name], playerid);
                    CreateZoneMapIcon(i);
                }
                
                // Always show icon for this player (even if it was just created or already exists)
                // Validate MapIconID is in valid range (0-99)
                if (ZoneData[i][MapIconID] != -1 && ZoneData[i][MapIconID] >= 0 && ZoneData[i][MapIconID] <= 99)
                {
                    new Float:centerX = (ZoneData[i][MinX] + ZoneData[i][MaxX]) / 2.0;
                    new Float:centerY = (ZoneData[i][MinY] + ZoneData[i][MaxY]) / 2.0;
                    if (!gZoneIconZSet[i] || gZoneIconAt[i][0] != centerX || gZoneIconAt[i][1] != centerY)
                    {
                        CA_FindZ_For2DCoord(centerX, centerY, gZoneIconZ[i]);
                        gZoneIconAt[i][0] = centerX;
                        gZoneIconAt[i][1] = centerY;
                        gZoneIconZSet[i] = true;
                    }
                    
                    new iconType = GetZoneIconType(ZoneData[i][Type]);
                    // Use MAPICON_LOCAL - icons show when player is nearby (both in big map and minimap)
                    // Note: SA-MP doesn't support showing in big map but hiding in minimap - it's all or nothing
                    SetPlayerMapIcon(playerid, ZoneData[i][MapIconID], centerX, centerY, gZoneIconZ[i], iconType, 0, MAPICON_LOCAL);
                }
                else
                {
                    printf("[ZONES WARNING] MapIconID invalido para zona '%s': %d (debe estar entre 0-99)", 
                           ZoneData[i][Name], ZoneData[i][MapIconID]);
                }
            }
        }
    }
    return 1;
}



