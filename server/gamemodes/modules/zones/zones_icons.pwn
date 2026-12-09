#include <pp-hooks>

// Get icon type based on zone type
stock GetZoneIconType(ZoneType:type)
{
    new iconType = 0;
    switch (type)
    {
        case ZONE_TYPE_MEDKIT: 
        {
            iconType = 22;
        }
        case ZONE_TYPE_AMMO: 
        {
            iconType = 6;
        }
        case ZONE_TYPE_VEHICLE: 
        {
            iconType = 55;
        }
        case ZONE_TYPE_NORMAL: 
        {
            iconType = 0; // default square icon
        }
        default: 
        {
            iconType = 0;
    }
    }
    return iconType;
}

// Create map icon for a zone at its center
stock CreateZoneMapIcon(zoneIndex)
{
    // Validate zone index
    if (zoneIndex < 0 || zoneIndex >= MAX_ZONES)
    {
        printf("[ZONES ICON ERROR] Índice de zona inválido: %d (MAX_ZONES: %d)", zoneIndex, MAX_ZONES);
        return 0;
    }
    
    
    if (ZoneData[zoneIndex][Type] == ZONE_TYPE_NONE || ZoneData[zoneIndex][Type] == ZONE_TYPE_NORMAL)
    {
        return 0; // Don't create icon for NONE or NORMAL type
    }
    
    // If icon already exists, don't recreate it (just return success)
    if (ZoneData[zoneIndex][MapIconID] != -1)
    {
        // Icon already created, but make sure it's shown to all connected players
        new Float:centerX = (ZoneData[zoneIndex][MinX] + ZoneData[zoneIndex][MaxX]) / 2.0;
        new Float:centerY = (ZoneData[zoneIndex][MinY] + ZoneData[zoneIndex][MaxY]) / 2.0;
        new Float:centerZ;
        CA_FindZ_For2DCoord(centerX, centerY, centerZ);
        new iconType = GetZoneIconType(ZoneData[zoneIndex][Type]);
        
        
        // Ensure icon is shown to all currently connected players
        new playersShown = 0;
        foreach (new playerid : Player)
        {
            if (IsPlayerConnected(playerid) && ZoneData[zoneIndex][MapIconID] >= 0 && ZoneData[zoneIndex][MapIconID] <= 99)
            {
                // Use MAPICON_LOCAL - icons show when player is nearby
                SetPlayerMapIcon(playerid, ZoneData[zoneIndex][MapIconID], centerX, centerY, centerZ, iconType, 0, MAPICON_LOCAL);
                playersShown++;
            }
        }
        return 1;
    }
    
    // Calculate center coordinates
    new Float:centerX = (ZoneData[zoneIndex][MinX] + ZoneData[zoneIndex][MaxX]) / 2.0;
    new Float:centerY = (ZoneData[zoneIndex][MinY] + ZoneData[zoneIndex][MaxY]) / 2.0;
    new Float:centerZ;
    CA_FindZ_For2DCoord(centerX, centerY, centerZ);
    
    // Get icon type based on zone type
    new iconType = GetZoneIconType(ZoneData[zoneIndex][Type]);
    
    if (iconType == 0 && ZoneData[zoneIndex][Type] != ZONE_TYPE_NORMAL)
    {
        printf("[ZONES ICON WARNING] - iconType es 0 pero Type no es NORMAL! Type: %d", _:ZoneData[zoneIndex][Type]);
    }
    
    // Use zone database ID + 10 as icon ID to avoid conflicts (marker.pwn uses 0, and we want to avoid low numbers)
    // This ensures each zone has a unique icon ID based on its database ID, not array index
    // Add 10 to avoid conflicts with marker.pwn (uses 0) and other systems
    new newMapIconID = ZoneData[zoneIndex][ID] + 10;
    
    // Validate MapIconID is within SA-MP limits (0-99)
    if (newMapIconID > 99)
    {
        // Use modulo to wrap around, but keep it in range 10-99 to avoid conflicts
        newMapIconID = ((ZoneData[zoneIndex][ID] - 1) % 90) + 10; // Range: 10-99
        printf("[ZONES ICON WARNING] MapIconID ajustado para zona '%s' (ID BD: %d) -> %d (límite SA-MP: 99)", 
               ZoneData[zoneIndex][Name], ZoneData[zoneIndex][ID], newMapIconID);
    }
    
    // Check if this icon ID is already in use by another zone
    for (new j = 0; j < MAX_ZONES; j++)
    {
        if (j != zoneIndex && ZoneData[j][MapIconID] == newMapIconID && ZoneData[j][ID] > 0)
        {
            // Conflict detected, use a different ID
            newMapIconID = ((ZoneData[zoneIndex][ID] * 7) % 90) + 10; // Different hash to avoid conflicts
            printf("[ZONES ICON WARNING] MapIconID %d ya está en uso, usando %d para zona '%s'", 
                   ZoneData[j][MapIconID], newMapIconID, ZoneData[zoneIndex][Name]);
            break;
        }
    }
    
    ZoneData[zoneIndex][MapIconID] = newMapIconID;
    
    // Create icon for all connected players
    new playersCreated = 0;
    foreach (new playerid : Player)
    {
        if (IsPlayerConnected(playerid) && ZoneData[zoneIndex][MapIconID] >= 0 && ZoneData[zoneIndex][MapIconID] <= 99)
        {
            // Use MAPICON_LOCAL - icons show when player is nearby
            SetPlayerMapIcon(playerid, ZoneData[zoneIndex][MapIconID], centerX, centerY, centerZ, iconType, 0, MAPICON_LOCAL);
            playersCreated++;
            printf("[ZONES ICON DEBUG] - Icono creado para jugador %d: MapIconID=%d, iconType=%d, pos=(%.2f, %.2f, %.2f)", 
                   playerid, ZoneData[zoneIndex][MapIconID], iconType, centerX, centerY, centerZ);
        }
    }
    
    printf("[ZONES] Map icon created for zone '%s' (type: %d) at (%.2f, %.2f, %.2f) with icon type %d and ID %d for %d players",
           ZoneData[zoneIndex][Name], _:ZoneData[zoneIndex][Type], centerX, centerY, centerZ, iconType, ZoneData[zoneIndex][MapIconID], playersCreated);
    
    return 1;
}



