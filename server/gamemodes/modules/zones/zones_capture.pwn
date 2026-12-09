#include <pp-hooks>

CMD:conq(playerid, params[])
{
    if (gZonesStoryHidden)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Las zonas del condado estan ocultas durante el evento.");

    new zone = GetPVarInt(playerid, "zone_id");

    if (!ConquestsEnabled)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Las conquistas de zonas estan deshabilitadas temporalmente.");
    
    if (RandomMode[playerid] == true) return SendWZMessage(playerid, COLOR_CRIMSON,
                "No puedes capturar zonas en modo random.");
    if (zone == -1)  return SendWZMessage(playerid, COLOR_CRIMSON,
                                              "No estas dentro de ninguna zona.");

    if (ZoneData[zone][ClanID] == PlayerClan[playerid][ClanID])
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Ya controlas esta zona.");

    new clan = PlayerClan[playerid][ClanID];
    if (clan <= 0)   return SendWZMessage(playerid, COLOR_CRIMSON,
                                              "Debes pertenecer a un clan.");

    if (ZoneData[zone][Capturing])
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Esta zona ya esta en proceso de captura.");

    if (IsPlayerInAnyVehicle(playerid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Debes estar fuera de tu vehiculo para capturar esta zona.");

    /* Check minimum online players required */
    new onlineCount = 0;
    foreach (new id : Player)
        if (IsPlayerConnected(id))
            ++onlineCount;

    // Allow admin level 3 on duty to bypass minimum player requirement
    new bool:canBypassMinPlayers = (Player[playerid][AdminLevel] >= 3 && Player[playerid][Duty] == true);
    
    if (onlineCount < ZCAP_MIN_ONLINE && !canBypassMinPlayers)
    {
        format(szString, sizeof(szString),
               "Se necesitan al menos %d jugadores conectados para capturar zonas, actualmente hay %d.",
               ZCAP_MIN_ONLINE, onlineCount);
        return SendWZMessage(playerid, COLOR_CRIMSON, szString);
    }

    /* Hay suficiente gente del mismo clan? */
    new count = 0;
    foreach (new id : Player)
        if (IsPlayerInGangZone(id, zone) && PlayerClan[id][ClanID] == clan && !IsPlayerInAnyVehicle(id) && GetPlayerHealth(id) > 0.0)
            ++count;

    // Use the same canBypassMinPlayers variable (already defined above)
    if (count < ZCAP_MIN_PLAYERS && !canBypassMinPlayers)
    {
        format(szString, sizeof(szString),
               "Se necesitan al menos %d miembros del clan para capturar esta zona, actualmente hay %d.",
               ZCAP_MIN_PLAYERS, count);
        return SendWZMessage(playerid, COLOR_CRIMSON, szString);
    }
    
    // If admin is bypassing, ensure at least 1 player (themselves)
    if (canBypassMinPlayers && count < 1)
    {
        return SendWZMessage(playerid, COLOR_CRIMSON, "Debes estar dentro de la zona para capturarla.");
    }

    /* ---------- INICIO DE CAPTURA ---------- */
    ZoneData[zone][Capturing] = 1;
    ZoneData[zone][CaptureClan] = clan;
    ZoneData[zone][CaptureStartTime] = GetTickCount();
    ZoneData[zone][CaptureBaseTime] = ZoneData[zone][CaptureTime];
    ZoneData[zone][CaptureLastPlayerCount] = count;
    ZoneData[zone][CaptureTimer] = -1; // Not used anymore, but keep for compatibility

    ClearZoneCaptureParticipants(zone);
    MarkCurrentCaptureContributors(zone);
    // Calculate initial multiplier and time
    new Float:multiplier = CalculateCaptureMultiplier(count);
    new initialTime = floatround(ZoneData[zone][CaptureBaseTime] / multiplier);

    /* Parpadeo en blanco (elige el color que quieras) */
    GangZoneFlashForAll(ZoneData[zone][GZID], PlayerClan[playerid][ClanColor]);

    format(szString, sizeof(szString), "%s {"COLOR_CREAM_EMBED"}esta capturando la zona {"COLOR_CRIMSON_EMBED"}%s{"COLOR_CREAM_EMBED"}, tienen %d segundos para defenderla.", PlayerClan[playerid][ClanName], ZoneData[zone][Name], initialTime / 1000);
    SendClientMessageToAll(PlayerClan[playerid][ClanColor], szString);

    format(szString, sizeof(szString),
           "%sEl clan %s%s%s ha iniciado la captura de la zona %s'%s'. %sTienen %d segundos para defenderla.",
           "{" COLOR_CREAM_EMBED "}",   // o bien COLOR_CREAM_EMBED si ya tiene llaves
           "{FFFFFF}",                  // color literal (blanco)
           PlayerClan[playerid][ClanName],
           "{" COLOR_CREAM_EMBED "}",
           "{FFFFFF}",
           ZoneData[zone][Name],
           "{" COLOR_CREAM_EMBED "}",
           initialTime / 1000
          );
    SendClientMessageToAll(-1, szString);

    // Create progress bars for ALL players in the zone (regardless of clan or vehicle)
    foreach (new id : Player)
    {
        if (IsPlayerInGangZone(id, zone))
        {
            CreateCaptureProgressBar(id, zone);
        }
    }

    return 1;
}

// Calculate capture speed multiplier based on player count
// Formula: multiplier = 1.0 + (playerCount - 2) * 0.2, maximum 2.0x
stock Float:CalculateCaptureMultiplier(playerCount)
{
    if (playerCount < ZCAP_MIN_PLAYERS)
        return 1.0;
    
    new Float:multiplier = 1.0 + (playerCount - ZCAP_MIN_PLAYERS) * 0.2;
    
    // Cap at 2.0x maximum
    if (multiplier > 2.0)
        multiplier = 2.0;
    
    return multiplier;
}

// Update capture progress for a zone
stock UpdateCaptureProgress(zone)
{
    if (!ZoneData[zone][Capturing])
        return 0;

    // Count alive players from capturing clan in the zone
    new playerCount = 0;
    new bool:hasAdminLevel3OnDuty = false;
    foreach (new id : Player)
    {
        if (IsPlayerInGangZone(id, zone) && 
            PlayerClan[id][ClanID] == ZoneData[zone][CaptureClan] && 
            !IsPlayerInAnyVehicle(id) &&
            GetPlayerHealth(id) > 0.0)
        {
            ++playerCount;
            // Check if this player is admin level 3 on duty
            if (Player[id][AdminLevel] >= 3 && Player[id][Duty] == true)
            {
                hasAdminLevel3OnDuty = true;
            }
            MarkZoneCaptureParticipant(zone, id);
        }
    }

    // Check minimum players requirement (allow admin level 3 on duty to capture alone)
    new minRequired = hasAdminLevel3OnDuty ? 1 : ZCAP_MIN_PLAYERS;
    if (playerCount < minRequired)
    {
        // Cancel capture - not enough players
        if (ZoneData[zone][CaptureTimer] != -1)
        {
            KillTimer(ZoneData[zone][CaptureTimer]);
            ZoneData[zone][CaptureTimer] = -1;
        }
        ZoneData[zone][Capturing] = 0;
        ZoneData[zone][CaptureStartTime] = 0;
        ZoneData[zone][CaptureBaseTime] = 0;
        ZoneData[zone][CaptureLastPlayerCount] = 0;
        ClearZoneCaptureParticipants(zone);

        GangZoneStopFlashForAll(ZoneData[zone][GZID]);
        GangZoneShowForAll(ZoneData[zone][GZID], ZoneData[zone][Color]);

        // Find clan name and color for message
        new clanName[32] = "Unknown";
        new clanColor = 0xFFFFFFFF; // Default white
        foreach (new id : Player)
        {
            if (PlayerClan[id][ClanID] == ZoneData[zone][CaptureClan])
            {
                format(clanName, sizeof(clanName), "%s", PlayerClan[id][ClanName]);
                clanColor = PlayerClan[id][ClanColor];
                break;
            }
        }

        format(szString, sizeof(szString),
               "%s {"COLOR_CREAM_EMBED"}ha fallado en capturar la zona {"COLOR_CRIMSON_EMBED"}%s",
               clanName, ZoneData[zone][Name]);
        SendClientMessageToAll(clanColor, szString);

        // Destroy progress bars for ALL players in the zone
        foreach (new id : Player)
        {
            if (IsPlayerInGangZone(id, zone))
            {
                DestroyCaptureProgressBar(id);
            }
        }

        return 0;
    }

    // Calculate current multiplier
    new Float:multiplier = CalculateCaptureMultiplier(playerCount);
    
    // Calculate elapsed time
    new elapsedTime = GetTickCount() - ZoneData[zone][CaptureStartTime];
    
    // Calculate required time with current multiplier
    new requiredTime = floatround(ZoneData[zone][CaptureBaseTime] / multiplier);
    
    // Check if capture is complete
    if (elapsedTime >= requiredTime)
    {
        // Complete the capture
        new playerid = INVALID_PLAYER_ID;
        foreach (new id : Player)
        {
            if (PlayerClan[id][ClanID] == ZoneData[zone][CaptureClan] && IsPlayerInGangZone(id, zone))
            {
                playerid = id;
                break;
            }
        }
        
        if (playerid != INVALID_PLAYER_ID)
        {
            FinishCapture(zone, playerid);
        }
        return 1;
    }

    // Update last player count
    ZoneData[zone][CaptureLastPlayerCount] = playerCount;
    
    // Update progress bars for ALL players in the zone (regardless of clan or vehicle)
    foreach (new id : Player)
    {
        if (IsPlayerInGangZone(id, zone))
        {
            UpdateCaptureProgressBar(id, zone);
        }
    }
    
    return 1;
}

// Periodic timer function to check all zones being captured
forward CheckCaptureProgress();
public CheckCaptureProgress()
{
    for (new i = 0; i < MAX_ZONES; i++)
    {
        if (ZoneData[i][Capturing])
        {
            UpdateCaptureProgress(i);
        }
    }
    return 1;
}

/* ------------------------------------------------
   Fin de la captura (exito o cancelacion manual)
------------------------------------------------ */
forward FinishCapture(zone, playerid);
public FinishCapture(zone, playerid)
{
    // Check if capture is still active (might have been cancelled)
    if (!ZoneData[zone][Capturing])
    {
        return 1;
    }

    // Verify there are still enough alive players from the capturing clan
    new count = 0;
    new bool:hasAdminLevel3OnDuty = false;
    foreach (new id : Player)
    {
        if (IsPlayerInGangZone(id, zone) && 
            PlayerClan[id][ClanID] == ZoneData[zone][CaptureClan] && 
            !IsPlayerInAnyVehicle(id) &&
            GetPlayerHealth(id) > 0.0)
        {
            ++count;
            // Check if this player is admin level 3 on duty
            if (Player[id][AdminLevel] >= 3 && Player[id][Duty] == true)
            {
                hasAdminLevel3OnDuty = true;
            }
        }
    }

    // If not enough players, cancel capture (allow admin level 3 on duty to capture alone)
    new minRequired = hasAdminLevel3OnDuty ? 1 : ZCAP_MIN_PLAYERS;
    if (count < minRequired)
    {
        GangZoneStopFlashForAll(ZoneData[zone][GZID]);
        GangZoneShowForAll(ZoneData[zone][GZID], ZoneData[zone][Color]);
        ZoneData[zone][Capturing] = 0;
        ZoneData[zone][CaptureStartTime] = 0;
        ZoneData[zone][CaptureBaseTime] = 0;
        ZoneData[zone][CaptureLastPlayerCount] = 0;
        ClearZoneCaptureParticipants(zone);

        format(szString, sizeof(szString),
               "%s {"COLOR_CREAM_EMBED"}ha fallado en capturar la zona {"COLOR_CRIMSON_EMBED"}%s",
               PlayerClan[playerid][ClanName], ZoneData[zone][Name]);
        SendClientMessageToAll(PlayerClan[playerid][ClanColor], szString);

        // Destroy progress bars for ALL players in the zone
        foreach (new id : Player)
        {
            if (IsPlayerInGangZone(id, zone))
            {
                DestroyCaptureProgressBar(id);
            }
        }

        return 1;
    }

    /* Detener parpadeo y dejar color definitivo */
    GangZoneStopFlashForAll(ZoneData[zone][GZID]);

    new previousClanId = ZoneData[zone][ClanID];
    ZoneData[zone][ClanID] = ZoneData[zone][CaptureClan];
    ZoneData[zone][Color] = PlayerClan[playerid][ClanColor];
    GangZoneShowForAll(ZoneData[zone][GZID], ZoneData[zone][Color]);

    ZoneData[zone][Capturing] = 0;
    ZoneData[zone][CaptureStartTime] = 0;
    ZoneData[zone][CaptureBaseTime] = 0;
    ZoneData[zone][CaptureLastPlayerCount] = 0;

    // Destroy progress bars for ALL players in the zone
    foreach (new id : Player)
    {
        if (IsPlayerInGangZone(id, zone))
        {
            DestroyCaptureProgressBar(id);
        }
    }

    format(szString, sizeof(szString), "{"COLOR_CREAM_EMBED"}ZONA CONQUISTADA! El clan {%06x}%s {"COLOR_CREAM_EMBED"}ha conquistado exitosamente la zona {"COLOR_CRIMSON_EMBED"}'%s'.",
           PlayerClan[playerid][ClanColor] >>> 8, PlayerClan[playerid][ClanName], ZoneData[zone][Name]);
    SendClientMessageToAll(-1, szString);

    // Lifetime captures + history only for players still finishing the capture.
    RecordZoneCapture(zone, previousClanId);

    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "UPDATE zones SET clan_id = %d WHERE id = %d",
                 ZoneData[zone][ClanID],
                 ZoneData[zone][ID]
                );
    mysql_tquery(Connection, szQuery);

    return 1;
}

stock HandleLeaveZone(playerid)
{
    new zoneid = GetPVarInt(playerid, "zone_id");
    if (ZoneData[zoneid][Capturing] &&
            ZoneData[zoneid][CaptureClan] == PlayerClan[playerid][ClanID])
    {
        // Destroy progress bar when player leaves
        DestroyCaptureProgressBar(playerid);
        // Update capture progress (will check minimum players and recalculate time)
        UpdateCaptureProgress(zoneid);
    }

    DeletePVar(playerid, "zone_id");
    return 1;
}

hook OnPlayerEnterGangZone(playerid, zoneid)
{
    // If zone is being captured, create progress bar for this player and update progress
    if (ZoneData[zoneid][Capturing])
    {
        // Create progress bar for this player (all players see the bar)
        CreateCaptureProgressBar(playerid, zoneid);
        
        // Update progress if player is from capturing clan and not in vehicle
        if (PlayerClan[playerid][ClanID] == ZoneData[zoneid][CaptureClan] &&
            !IsPlayerInAnyVehicle(playerid) &&
            GetPlayerHealth(playerid) > 0.0)
        {
            MarkZoneCaptureParticipant(zoneid, playerid);
            UpdateCaptureProgress(zoneid);
        }
    }
    
    return 1;
}

hook OnPlayerLeaveGangZone(playerid, zoneid)
{
    // Destroy progress bar when player leaves zone
    DestroyCaptureProgressBar(playerid);
    
    HandleLeaveZone(playerid);
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    if (RandomMode[playerid] == false)
    {
        HandleLeaveZone(playerid);
    }
    return 1;
}

hook OnPlayerStateChange(playerid, PLAYER_STATE:newstate, PLAYER_STATE:oldstate)
{
    if (RandomMode[playerid] == true)
        return 1;

    new zoneid = GetPVarInt(playerid, "zone_id");
    
    // Check if player is in a zone being captured by their clan
    if (zoneid != -1 && ZoneData[zoneid][Capturing] && 
        PlayerClan[playerid][ClanID] == ZoneData[zoneid][CaptureClan])
    {
        // Player entered a vehicle (driver or passenger)
        if (newstate == PLAYER_STATE_DRIVER || newstate == PLAYER_STATE_PASSENGER)
        {
            // Player entered vehicle - remove from capture count
            UpdateCaptureProgress(zoneid);
        }
        // Player exited a vehicle (was driver or passenger, now on foot)
        else if (oldstate == PLAYER_STATE_DRIVER || oldstate == PLAYER_STATE_PASSENGER)
        {
            // Player exited vehicle - check if they can rejoin capture
            // Only update if they're alive and in the zone
            if (GetPlayerHealth(playerid) > 0.0 && IsPlayerInGangZone(playerid, zoneid))
            {
                UpdateCaptureProgress(zoneid);
            }
        }
    }
    
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    // Destroy progress bar on disconnect (from zones_progressbar)
    DestroyCaptureProgressBar(playerid);
    ClearPlayerCaptureParticipation(playerid);

    // Check and update conquests status when player disconnects (from zones_conquest)
    // Use a small delay to ensure player count is accurate
    SetTimer("CheckAndUpdateConquestsStatus", 500, false);
    return 1;
}

