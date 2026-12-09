#include <pp-hooks>

// reset all zones before boundary change (stop captures, reset clan ownership, update DB)
forward ResetZonesForBoundaryChange(previousBoundaryID);
public ResetZonesForBoundaryChange(previousBoundaryID)
{
    printf("[ZONES] Reseteando todas las zonas antes del cambio de boundary...");
    
    new zonesReset = 0;
    new capturesStopped = 0;
    
    // if previousBoundaryID is provided, reset clan_id for ALL zones of that boundary in database
    if (previousBoundaryID >= 0 && previousBoundaryID < 5)
    {
        mysql_format(Connection, szQuery, sizeof(szQuery),
            "UPDATE zones SET clan_id = 0 WHERE boundary_id = %d",
            previousBoundaryID);
        mysql_tquery(Connection, szQuery);
        printf("[ZONES] Reseteando clan_id de todas las zonas del boundary %d en la base de datos", previousBoundaryID);
    }
    
    // reset all currently loaded zones (they belong to the previous boundary)
    for (new i = 0; i < MAX_ZONES; i++)
    {
        if (ZoneData[i][ID] > 0 && ZoneData[i][GZID] != INVALID_GANG_ZONE)
        {
            // stop any ongoing capture
            if (ZoneData[i][Capturing] == 1)
            {
                if (ZoneData[i][CaptureTimer] != -1)
                {
                    KillTimer(ZoneData[i][CaptureTimer]);
                    ZoneData[i][CaptureTimer] = -1;
                }
                
                // stop flashing
                GangZoneStopFlashForAll(ZoneData[i][GZID]);
                
                // Destroy progress bars for ALL players in the zone
                foreach (new id : Player)
                {
                    if (IsPlayerInGangZone(id, i))
                    {
                        DestroyCaptureProgressBar(id);
                    }
                }
                
                ZoneData[i][Capturing] = 0;
                ZoneData[i][CaptureClan] = 0;
                ZoneData[i][CaptureStartTime] = 0;
                ZoneData[i][CaptureBaseTime] = 0;
                ZoneData[i][CaptureLastPlayerCount] = 0;
                capturesStopped++;
            }
            
            // reset clan ownership if zone was captured
            if (ZoneData[i][ClanID] > 0)
            {
                // reset color to default gray
                ZoneData[i][Color] = 0xCCCCCCAA;
                
                // update visual for all players
                GangZoneShowForAll(ZoneData[i][GZID], ZoneData[i][Color]);
                
                ZoneData[i][ClanID] = 0;
                zonesReset++;
            }
        }
    }
    
    printf("[ZONES] Reset completado: %d zonas reseteadas en memoria, %d capturas detenidas", zonesReset, capturesStopped);
    return 1;
}

// reload zones for active boundary (hide all current zones and load new ones)
forward ReloadZonesForActiveBoundary(previousBoundaryID);
public ReloadZonesForActiveBoundary(previousBoundaryID)
{
    printf("[ZONES] Recargando zonas para boundary activo...");
    
    // first, reset all zones (stop captures, reset ownership)
    // if previousBoundaryID is provided, reset clan_id for all zones of that boundary in DB
    ResetZonesForBoundaryChange(previousBoundaryID);
    
    // wait a bit for DB updates to complete, then hide and reload
    SetTimer("ReloadZonesAfterReset", 500, false);
    
    return 1;
}

forward ReloadZonesAfterReset();
public ReloadZonesAfterReset()
{
    // hide all current zones from all players
    for (new i = 0; i < MAX_ZONES; i++)
    {
        if (ZoneData[i][GZID] != INVALID_GANG_ZONE)
        {
            // hide zone from all players
            foreach (new playerid : Player)
            {
                if (IsPlayerConnected(playerid))
                {
                    GangZoneHideForPlayer(playerid, ZoneData[i][GZID]);
                    
                    // hide map icon if exists
                    if (ZoneData[i][MapIconID] != -1)
                    {
                        RemovePlayerMapIcon(playerid, ZoneData[i][MapIconID]);
                    }
                }
            }
            
            // destroy gang zone
            GangZoneDestroy(ZoneData[i][GZID]);
            ZoneData[i][GZID] = INVALID_GANG_ZONE;
        }
        
        // reset zone data
        ZoneData[i][ID] = 0;
        ZoneData[i][Name][0] = '\0';
        ZoneData[i][ClanID] = 0;
        ZoneData[i][Type] = ZONE_TYPE_NONE;
        ZoneData[i][Color] = 0;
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
    }
    
    // reset total zones counter
    totalZones = 0;
    
    // reload zones from database (will filter by active boundary)
    LoadZonesFromDatabase();
    
    return 1;
}

// Hide county zones and icons without clearing clan ownership.
stock Zones_SetStoryMode(bool:hidden)
{
    gZonesStoryHidden = hidden;
    if (hidden)
    {
        for (new i = 0; i < MAX_ZONES; i++)
        {
            if (ZoneData[i][GZID] == INVALID_GANG_ZONE)
                continue;

            if (ZoneData[i][Capturing] == 1)
            {
                if (ZoneData[i][CaptureTimer] != -1)
                {
                    KillTimer(ZoneData[i][CaptureTimer]);
                    ZoneData[i][CaptureTimer] = -1;
                }
                GangZoneStopFlashForAll(ZoneData[i][GZID]);
                foreach (new id : Player)
                {
                    if (IsPlayerInGangZone(id, i))
                        DestroyCaptureProgressBar(id);
                }
                ZoneData[i][Capturing] = 0;
                ZoneData[i][CaptureClan] = 0;
            }

            foreach (new playerid : Player)
            {
                if (!IsPlayerConnected(playerid))
                    continue;
                GangZoneHideForPlayer(playerid, ZoneData[i][GZID]);
                if (ZoneData[i][MapIconID] != -1)
                    RemovePlayerMapIcon(playerid, ZoneData[i][MapIconID]);
            }
        }
        printf("[zones] hidden for story");
        return 1;
    }

    foreach (new playerid : Player)
    {
        if (IsPlayerConnected(playerid) && Player[playerid][Logged])
            ShowZonesToPlayer(playerid);
    }
    printf("[zones] restored after story");
    return 1;
}



