#include <pp-hooks>
#include <progress2>

// Forward declaration
forward Float:CalculateCaptureMultiplier(playerCount);

new PlayerCaptureBar[MAX_PLAYERS] = {INVALID_PLAYER_BAR_ID, ...};

// Create capture progress bar for a player
stock CreateCaptureProgressBar(playerid, zone)
{
    // Destroy existing bar if any
    if (PlayerCaptureBar[playerid] != INVALID_PLAYER_BAR_ID)
    {
        DestroyPlayerProgressBar(playerid, PlayerCaptureBar[playerid]);
        PlayerCaptureBar[playerid] = INVALID_PLAYER_BAR_ID;
    }

    // Get capturing clan color
    new barColor = 0xFF1C1CFF; // Default red
    foreach (new id : Player)
    {
        if (PlayerClan[id][ClanID] == ZoneData[zone][CaptureClan])
        {
            barColor = PlayerClan[id][ClanColor];
            break;
        }
    }

    // Calculate initial required time with current multiplier
    new playerCount = 0;
    foreach (new id : Player)
    {
        if (IsPlayerInGangZone(id, zone) && 
            PlayerClan[id][ClanID] == ZoneData[zone][CaptureClan] && 
            !IsPlayerInAnyVehicle(id) &&
            GetPlayerHealth(id) > 0.0)
            ++playerCount;
    }
    new Float:multiplier = CalculateCaptureMultiplier(playerCount);
    new Float:requiredTime = float(ZoneData[zone][CaptureBaseTime]) / multiplier;

    // Create progress bar at bottom of screen (full width, no margins)
    // Screen resolution: 640x448, Y = 443.0 to be at bottom (448 - 5 = 443)
    PlayerCaptureBar[playerid] = CreatePlayerProgressBar(
        playerid,
        0.0,            // X position (no left margin, edge to edge)
        443.0,          // Y position (at bottom: 448 - 5 = 443)
        640.0,          // Width (full screen width, no margins)
        5.0,            // Height (reduced for less visual impact)
        barColor,       // Color (clan color)
        requiredTime,   // Max value (required time in ms)
        BAR_DIRECTION_RIGHT
    );

    // Show the bar immediately and set initial value
    if (PlayerCaptureBar[playerid] != INVALID_PLAYER_BAR_ID)
    {
        // Set initial value to 0 (elapsed time at start)
        SetPlayerProgressBarValue(playerid, PlayerCaptureBar[playerid], 0.0);
        // Show the bar
        ShowPlayerProgressBar(playerid, PlayerCaptureBar[playerid]);
        
        printf("[ZONES] Progress bar created for player %d: zone=%d, maxValue=%.2f, color=0x%08x", 
               playerid, zone, requiredTime, barColor);
    }
    else
    {
        printf("[ZONES] ERROR: Failed to create progress bar for player %d, zone %d", playerid, zone);
    }

    return 1;
}

// Update capture progress bar for a player
stock UpdateCaptureProgressBar(playerid, zone)
{
    if (PlayerCaptureBar[playerid] == INVALID_PLAYER_BAR_ID || !ZoneData[zone][Capturing])
        return 0;

    // Calculate elapsed time
    new elapsedTime = GetTickCount() - ZoneData[zone][CaptureStartTime];
    
    // Count players and calculate multiplier
    new playerCount = 0;
    foreach (new id : Player)
    {
        if (IsPlayerInGangZone(id, zone) && 
            PlayerClan[id][ClanID] == ZoneData[zone][CaptureClan] && 
            !IsPlayerInAnyVehicle(id) &&
            GetPlayerHealth(id) > 0.0)
            ++playerCount;
    }
    new Float:multiplier = CalculateCaptureMultiplier(playerCount);
    new Float:requiredTime = float(ZoneData[zone][CaptureBaseTime]) / multiplier;

    // Update max value if multiplier changed
    new Float:currentMax = GetPlayerProgressBarMaxValue(playerid, PlayerCaptureBar[playerid]);
    if (floatabs(currentMax - requiredTime) > 1.0)
    {
        SetPlayerProgressBarMaxValue(playerid, PlayerCaptureBar[playerid], requiredTime);
    }

    // Update progress value
    SetPlayerProgressBarValue(playerid, PlayerCaptureBar[playerid], float(elapsedTime));

    // Update color if clan color changed
    new barColor = 0xFF1C1CFF;
    foreach (new id : Player)
    {
        if (PlayerClan[id][ClanID] == ZoneData[zone][CaptureClan])
        {
            barColor = PlayerClan[id][ClanColor];
            break;
        }
    }
    new currentColor = GetPlayerProgressBarColour(playerid, PlayerCaptureBar[playerid]);
    if (currentColor != barColor)
    {
        SetPlayerProgressBarColour(playerid, PlayerCaptureBar[playerid], barColor);
    }

    return 1;
}

// Destroy capture progress bar for a player
stock DestroyCaptureProgressBar(playerid)
{
    if (PlayerCaptureBar[playerid] != INVALID_PLAYER_BAR_ID)
    {
        DestroyPlayerProgressBar(playerid, PlayerCaptureBar[playerid]);
        PlayerCaptureBar[playerid] = INVALID_PLAYER_BAR_ID;
    }
    return 1;
}

