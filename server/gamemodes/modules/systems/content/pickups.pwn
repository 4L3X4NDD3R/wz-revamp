#include <pp-hooks>

forward IsBoundaryStateReady();

#define MAX_CUSTOM_PICKUPS 100
#define MAX_CLANS 128
#define PARACHUTE_COOLDOWN_MS 240000 // 4 minutes in milliseconds
#define PARACHUTE_COOLDOWN_MS_VIP 120000 // 2 minutes in milliseconds for VIP

enum PickupType {
    PICKUP_TYPE_NONE,
    PICKUP_TYPE_PARACHUTE,
}

enum E_PICKUP_DATA {
    DBID, // database ID
    ID, // pickup ID from CreatePickup
    ClanID,
    BoundaryID, // boundary_id (condado) al que pertenece el pickup
    ObjectID, // https://sampwiki.blast.hk/wiki/Pickup_IDs
    PickupType:Type,
    Float:X,
    Float:Y,
    Float:Z,
    Text3D:LabelID // 3D text label
}

enum E_TEMP_PICKUP_DATA {
    ObjectID,
    PickupType:Type,
    Float:X,
    Float:Y,
    Float:Z,
    ClanID
}

new Pickup[MAX_CUSTOM_PICKUPS][E_PICKUP_DATA];
new TempPickup[MAX_PLAYERS][E_TEMP_PICKUP_DATA];
new totalPickups = 0;
new ParachuteZoneList[MAX_PLAYERS][MAX_ZONES]; // stores zone indices for dialog
new ParachuteZoneCount[MAX_PLAYERS]; // number of zones in the dialog
new selectedPickup[MAX_PLAYERS] = {-1, ...};
new PickupClans[MAX_PLAYERS][MAX_CLANS]; // stores clan IDs for dialog
new PickupClanCount[MAX_PLAYERS]; // number of clans in the dialog
new ParachuteLastUse[MAX_PLAYERS]; // timestamp of last parachute use

hook OnGameModeInit() {
    for (new i = 0; i < MAX_CUSTOM_PICKUPS; i++) {
        Pickup[i][DBID] = 0;
        Pickup[i][ID] = INVALID_PICKUP;
        Pickup[i][ObjectID] = INVALID_OBJECT_ID;
        Pickup[i][Type] = PICKUP_TYPE_NONE;
        Pickup[i][X] = 0.0;
        Pickup[i][Y] = 0.0;
        Pickup[i][Z] = 0.0;
        Pickup[i][LabelID] = Text3D:INVALID_3DTEXT_ID;
        Pickup[i][BoundaryID] = 0;
    }
    
    // load pickups will be called after boundaries system is initialized
    // use a timer to ensure boundaries are ready
    SetTimer("LoadPickupsForActiveBoundary", 1000, false);
    return 1;
}

hook OnPlayerConnect(playerid) {
    ParachuteLastUse[playerid] = 0;
    return 1;
}

// load pickups for active boundary
forward LoadPickupsForActiveBoundary();
public LoadPickupsForActiveBoundary() {
    if (!IsBoundaryStateReady()) {
        SetTimer("LoadPickupsForActiveBoundary", 1000, false);
        return 1;
    }

    yield 1;
    new activeBoundaryID = GetActiveBoundaryID();
    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "SELECT * FROM pickups WHERE boundary_id = %d", activeBoundaryID);
    await mysql_aquery(Connection, szQuery);
    OnPickupsLoaded();
    return 1;
}

// reload pickups when boundary changes (destroy old, load new)
forward ReloadPickupsForActiveBoundary();
public ReloadPickupsForActiveBoundary() {
    // destroy all existing pickups
    for (new i = 0; i < MAX_CUSTOM_PICKUPS; i++) {
        if (Pickup[i][ID] != INVALID_PICKUP) {
            DestroyPickup(Pickup[i][ID]);
            Pickup[i][ID] = INVALID_PICKUP;
        }
        if (IsValidDynamic3DTextLabel(Pickup[i][LabelID])) {
            DestroyDynamic3DTextLabel(Pickup[i][LabelID]);
            Pickup[i][LabelID] = Text3D:INVALID_3DTEXT_ID;
        }
        // reset pickup data
        Pickup[i][DBID] = 0;
        Pickup[i][ObjectID] = INVALID_OBJECT_ID;
        Pickup[i][Type] = PICKUP_TYPE_NONE;
        Pickup[i][X] = 0.0;
        Pickup[i][Y] = 0.0;
        Pickup[i][Z] = 0.0;
        Pickup[i][ClanID] = 0;
        Pickup[i][BoundaryID] = 0;
    }
    
    totalPickups = 0;
    
    // load pickups for new active boundary
    LoadPickupsForActiveBoundary();
    
    printf("[PICKUPS] Reloaded pickups for new active boundary");
    return 1;
}

// Drop county pickups for a story fight. Ownership stays in the database.
stock Pickups_HideForStory()
{
    for (new i = 0; i < MAX_CUSTOM_PICKUPS; i++)
    {
        if (Pickup[i][ID] != INVALID_PICKUP)
        {
            DestroyPickup(Pickup[i][ID]);
            Pickup[i][ID] = INVALID_PICKUP;
        }
        if (IsValidDynamic3DTextLabel(Pickup[i][LabelID]))
        {
            DestroyDynamic3DTextLabel(Pickup[i][LabelID]);
            Pickup[i][LabelID] = Text3D:INVALID_3DTEXT_ID;
        }
        Pickup[i][DBID] = 0;
        Pickup[i][ObjectID] = INVALID_OBJECT_ID;
        Pickup[i][Type] = PICKUP_TYPE_NONE;
        Pickup[i][X] = 0.0;
        Pickup[i][Y] = 0.0;
        Pickup[i][Z] = 0.0;
        Pickup[i][ClanID] = 0;
        Pickup[i][BoundaryID] = 0;
    }
    totalPickups = 0;
    printf("[pickups] hidden for story");
    return 1;
}

stock Pickups_RestoreForStory()
{
    LoadPickupsForActiveBoundary();
    printf("[pickups] restore requested");
    return 1;
}

hook OnGameModeExit() {
    for (new i = 0; i < MAX_CUSTOM_PICKUPS; i++) {
        if (Pickup[i][ID] != INVALID_PICKUP) {
            DestroyPickup(Pickup[i][ID]);
            Pickup[i][ID] = INVALID_PICKUP;
        }
        if (IsValidDynamic3DTextLabel(Pickup[i][LabelID])) {
            DestroyDynamic3DTextLabel(Pickup[i][LabelID]);
            Pickup[i][LabelID] = Text3D:INVALID_3DTEXT_ID;
        }
    }
    return 1;
}

stock CreatePickupLabel(pickupIndex, color) {
    if (Pickup[pickupIndex][Type] != PICKUP_TYPE_PARACHUTE) {
        return 0;
    }
    
    // destroy old label if exists
    if (IsValidDynamic3DTextLabel(Pickup[pickupIndex][LabelID])) {
        DestroyDynamic3DTextLabel(Pickup[pickupIndex][LabelID]);
    }
    
    new labelText[128];
    format(labelText, sizeof(labelText), "Lanzarme en paracaidas en...");
    
    // if color is -1, use default gray
    new finalColor = (color == -1) ? 0xCCCCCCAA : color;
    
    // create label above pickup
    Pickup[pickupIndex][LabelID] = CreateDynamic3DTextLabel(
        labelText,
        SOLID(finalColor),
        Pickup[pickupIndex][X],
        Pickup[pickupIndex][Y],
        Pickup[pickupIndex][Z] + 1.0,
        15.0,
        .testlos = 1
    );
    
    return 1;
}

stock UpdatePickupLabel(pickupIndex) {
    if (Pickup[pickupIndex][Type] != PICKUP_TYPE_PARACHUTE) {
        return 0;
    }
    
    if (Pickup[pickupIndex][ClanID] <= 0) {
        CreatePickupLabel(pickupIndex, -1);
        return 1;
    }
    
    yield 1;
    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "SELECT color FROM clans WHERE id = %d LIMIT 1",
                 Pickup[pickupIndex][ClanID]
                );
    await mysql_aquery(Connection, szQuery);

    new color = -1;
    if (cache_num_rows() > 0) {
        new colorStr[12];
        cache_get_value_name(0, "color", colorStr);
        color = HexToInt(colorStr);
    }
    
    CreatePickupLabel(pickupIndex, color);
    return 1;
}

stock OnPickupsLoaded() {
    new rows = cache_num_rows();
    if (rows == 0) {
        print("[PICKUPS] No pickups found in database for active boundary.");
        return 1;
    }
    
    new activeBoundaryID = GetActiveBoundaryID();
    printf("[PICKUPS] Loading %d pickups from database for boundary ID: %d", rows, activeBoundaryID);
    
    new validPickups = 0;
    new dbID;
    new parachuteSlots[MAX_CUSTOM_PICKUPS];
    new parachuteCount = 0;
    
    for (new i = 0; i < rows && i < MAX_CUSTOM_PICKUPS; i++) {
        cache_get_value_name_int(i, "id", dbID);
        Pickup[i][DBID] = dbID;
        cache_get_value_name_int(i, "clan_id", Pickup[i][ClanID]);
        cache_get_value_name_int(i, "boundary_id", Pickup[i][BoundaryID]);
        cache_get_value_name_int(i, "object_id", Pickup[i][ObjectID]);
        cache_get_value_name_int(i, "type", _:Pickup[i][Type]);
        cache_get_value_name_float(i, "x", Pickup[i][X]);
        cache_get_value_name_float(i, "y", Pickup[i][Y]);
        cache_get_value_name_float(i, "z", Pickup[i][Z]);
        
        new pickupid = CreatePickup(Pickup[i][ObjectID], 1, Pickup[i][X], Pickup[i][Y], Pickup[i][Z], 0);
        
        if (pickupid == -1) {
            printf("[PICKUPS] Error: Failed to create pickup at (%.2f, %.2f, %.2f)", 
                   Pickup[i][X], Pickup[i][Y], Pickup[i][Z]);
            continue;
        }
        
        Pickup[i][ID] = pickupid;
        Pickup[i][LabelID] = Text3D:INVALID_3DTEXT_ID;
        validPickups++;
        totalPickups++;
        
        if (Pickup[i][Type] == PICKUP_TYPE_PARACHUTE) {
            parachuteSlots[parachuteCount++] = i;
        }
        
        printf("[PICKUPS] Pickup created - DB ID: %d, Pickup ID: %d, Boundary ID: %d, Model: %d, Type: %d, Pos: (%.2f, %.2f, %.2f)", 
               dbID, pickupid, Pickup[i][BoundaryID], Pickup[i][ObjectID], _:Pickup[i][Type], 
               Pickup[i][X], Pickup[i][Y], Pickup[i][Z]);
    }
    
    printf("[PICKUPS] Loaded %d valid pickups from %d database rows for boundary ID: %d", validPickups, rows, activeBoundaryID);

    // labels query the db; wait until cache from the pickups SELECT is fully consumed
    for (new i = 0; i < parachuteCount; i++) {
        UpdatePickupLabel(parachuteSlots[i]);
    }
    return 1;
}

hook OnPlayerPickUpPickup(playerid, pickupid) {
    new pickupIndex = -1;
    
    // find pickup index by pickupid
    for (new i = 0; i < MAX_CUSTOM_PICKUPS; i++) {
        if (Pickup[i][ID] == pickupid) {
            pickupIndex = i;
            break;
        }
    }
    
    if (pickupIndex == -1) {
        return 1;
    }

    if(Pickup[pickupIndex][Type] == PICKUP_TYPE_NONE) {
        SendClientMessage(playerid, -1, "Este pickup no tiene un tipo definido, contacta un administrador.");
        return 1;
    }
    
    // check if pickup type is parachute
    if (Pickup[pickupIndex][Type] == PICKUP_TYPE_PARACHUTE) {
        if (CallLocalFunction("Story_IsRunning", ""))
            return 1;

        // check if player clan_id matches pickup clan_id
        if (PlayerClan[playerid][ClanID] != Pickup[pickupIndex][ClanID] || PlayerClan[playerid][ClanID] == 0) {
            return 1;
        }
        
        // check cooldown
        new currentTime = GetTickCount();
        new timeSinceLastUse = currentTime - ParachuteLastUse[playerid];
        new cooldownParachute = (Player[playerid][VIPLevel] >= 1) ? PARACHUTE_COOLDOWN_MS_VIP : PARACHUTE_COOLDOWN_MS;
        
        if (ParachuteLastUse[playerid] > 0 && timeSinceLastUse < cooldownParachute) {
            new remainingTime = cooldownParachute - timeSinceLastUse;
            new remainingSeconds = remainingTime / 1000;
            new remainingMinutes = remainingSeconds / 60;
            remainingSeconds = remainingSeconds % 60;
            
            format(szString, sizeof(szString), "Debes esperar %d minutos y %d segundos antes de usar el paracaidas nuevamente.", remainingMinutes, remainingSeconds);
            SendClientMessage(playerid, -1, szString);
            return 1;
        }
        
        // build list of zones conquered by the clan
        new zoneList[2048] = "";
        ParachuteZoneCount[playerid] = 0;
        
        for (new i = 0; i < totalZones; i++) {
            if (ZoneData[i][ClanID] == PlayerClan[playerid][ClanID] && ZoneData[i][ClanID] > 0) {
                // store the zone index for this dialog item
                ParachuteZoneList[playerid][ParachuteZoneCount[playerid]] = i;
                
                if (ParachuteZoneCount[playerid] > 0) {
                    strcat(zoneList, "\n");
                }
                strcat(zoneList, ZoneData[i][Name]);
                ParachuteZoneCount[playerid]++;
            }
        }
        
        if (ParachuteZoneCount[playerid] == 0) {
            // check cooldown even if no zones
            if (ParachuteLastUse[playerid] > 0 && timeSinceLastUse < cooldownParachute) {
                new remainingTime = cooldownParachute - timeSinceLastUse;
                new remainingSeconds = remainingTime / 1000;
                new remainingMinutes = remainingSeconds / 60;
                remainingSeconds = remainingSeconds % 60;
                
                format(szString, sizeof(szString), "Debes esperar %d minutos y %d segundos antes de usar el paracaidas nuevamente.", remainingMinutes, remainingSeconds);
                SendClientMessage(playerid, -1, szString);
            } else {
                SendClientMessage(playerid, -1, "Tu clan no tiene ninguna zona conquistada.");
            }
            return 1;
        }

        SetPlayerPos(playerid, Pickup[pickupIndex][X], Pickup[pickupIndex][Y] + 2.0, Pickup[pickupIndex][Z] + 1.0);

        yield 1;
        new listitem, inputtext[128];
        if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, 
                    "Zonas conquistadas", zoneList, "Cerrar", "", listitem, inputtext))
            return 1;
        if (!IsPlayerConnected(playerid))
            return 1;

        currentTime = GetTickCount();
        timeSinceLastUse = currentTime - ParachuteLastUse[playerid];
        cooldownParachute = (Player[playerid][VIPLevel] >= 1) ? PARACHUTE_COOLDOWN_MS_VIP : PARACHUTE_COOLDOWN_MS;
        
        if (ParachuteLastUse[playerid] > 0 && timeSinceLastUse < cooldownParachute) {
            new remainingTime = cooldownParachute - timeSinceLastUse;
            new remainingSeconds = remainingTime / 1000;
            new remainingMinutes = remainingSeconds / 60;
            remainingSeconds = remainingSeconds % 60;
            
            format(szString, sizeof(szString), "Debes esperar %d minutos y %d segundos antes de usar el paracaidas nuevamente.", remainingMinutes, remainingSeconds);
            SendClientMessage(playerid, -1, szString);
            return 1;
        }
        
        if (listitem < 0 || listitem >= ParachuteZoneCount[playerid]) {
            return 1;
        }
        
        new zoneIndex = ParachuteZoneList[playerid][listitem];
        new Float:centerX = (ZoneData[zoneIndex][MinX] + ZoneData[zoneIndex][MaxX]) / 2.0;
        new Float:centerY = (ZoneData[zoneIndex][MinY] + ZoneData[zoneIndex][MaxY]) / 2.0;
        new Float:groundZ;
        CA_FindZ_For2DCoord(centerX, centerY, groundZ);
        SetPlayerPos(playerid, centerX, centerY, groundZ + 500.0);
        GivePlayerWeapon(playerid, WEAPON_PARACHUTE, 1);
        TogglePlayerControllable(playerid, false);

        PlayerPlaySound(playerid, 17801, centerX, centerY, groundZ + 500.0);
        SetTimerEx("ParachuteTimer", 6500, false, "i", playerid);
        TextDrawShowForPlayer(playerid, black_screen);
        
        ParachuteLastUse[playerid] = currentTime;
        return 1;
    }

    SetPlayerPos(playerid, Pickup[pickupIndex][X], Pickup[pickupIndex][Y] + 2.0, Pickup[pickupIndex][Z] + 1.0);
    
    return 1;
}

forward ParachuteTimer(playerid);
public ParachuteTimer(playerid) {
    TogglePlayerControllable(playerid, true);
    TextDrawHideForPlayer(playerid, black_screen);
    return 1;
}

CMD:pickups(playerid, params[]) {
    if (Player[playerid][AdminLevel] < 3) return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes permiso para usar este comando.");
    ShowPickupsDialog(playerid);
    return 1;
}

stock bool:Pickup_FillClanList(playerid, list[], len) {
    yield 1;
    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "SELECT `id`,`name` FROM `clans` ORDER BY `name` ASC"
                );
    await mysql_aquery(Connection, szQuery);
    if (!IsPlayerConnected(playerid))
        return false;

    new rows = cache_num_rows();
    if (rows <= 0)
        return false;

    if (rows > MAX_CLANS) rows = MAX_CLANS;
    PickupClanCount[playerid] = rows;

    format(list, len, "Ninguno (0)\n");
    new tmpName[528];
    new id;

    PickupClans[playerid][0] = 0;

    for (new i = 0; i < rows; i++) {
        cache_get_value_name_int(i, "id", id);
        cache_get_value_name(i, "name", tmpName, sizeof(tmpName));

        PickupClans[playerid][i + 1] = id;

        format(list, len, "%s%s (ID: %d)\n", list, tmpName, id);
    }
    return true;
}

stock ShowPickupEditMenu(playerid) {
    yield 1;
    new listitem, inputtext[128];

    for (;;) {
        if (selectedPickup[playerid] == -1)
            return 1;

        if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, "Opciones", 
                    "Teletransportar\nEditar X\nEditar Y\nEditar Z\nEditar Tipo\nEditar Clan ID\n{FF0000}Eliminar", 
                    "Escoger", "Cerrar", listitem, inputtext))
            return 1;
        if (!IsPlayerConnected(playerid))
            return 1;

        new pickupIndex = selectedPickup[playerid];
        if (pickupIndex == -1)
            return 1;

        switch (listitem) {
            case 0: {
                new Float:groundZ;
                CA_FindZ_For2DCoord(Pickup[pickupIndex][X], Pickup[pickupIndex][Y], groundZ);
                SetPlayerPos(playerid, Pickup[pickupIndex][X], Pickup[pickupIndex][Y] + 2.0, groundZ + 1.0);
                SendWZMessage(playerid, COLOR_GREEN, "Te has teletransportado al pickup.");
                return 1;
            }
            case 1: {
                format(szString, sizeof(szString), "Coordenada X actual: %.2f\n\nIngresa la nueva coordenada X:", Pickup[pickupIndex][X]);
                if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Editar X", szString, "Aceptar", "Cancelar", listitem, inputtext))
                    continue;

                new Float:newX = floatstr(inputtext);

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "UPDATE pickups SET x = %f WHERE id = %d",
                             newX,
                             Pickup[pickupIndex][DBID]
                            );
                mysql_tquery(Connection, szQuery);

                DestroyPickup(Pickup[pickupIndex][ID]);
                new pickupid = CreatePickup(Pickup[pickupIndex][ObjectID], 1, newX, Pickup[pickupIndex][Y], Pickup[pickupIndex][Z], 0);

                if (pickupid == -1) {
                    SendWZMessage(playerid, COLOR_CRIMSON, "Error al crear el pickup en la nueva posicion.");
                    continue;
                }

                Pickup[pickupIndex][X] = newX;
                Pickup[pickupIndex][ID] = pickupid;

                if (Pickup[pickupIndex][Type] == PICKUP_TYPE_PARACHUTE && IsValidDynamic3DTextLabel(Pickup[pickupIndex][LabelID])) {
                    Streamer_SetFloatData(STREAMER_TYPE_3D_TEXT_LABEL, Pickup[pickupIndex][LabelID], E_STREAMER_X, newX);
                }

                SendWZMessage(playerid, COLOR_GREEN, "Coordenada X actualizada correctamente.");
            }
            case 2: {
                format(szString, sizeof(szString), "Coordenada Y actual: %.2f\n\nIngresa la nueva coordenada Y:", Pickup[pickupIndex][Y]);
                if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Editar Y", szString, "Aceptar", "Cancelar", listitem, inputtext))
                    continue;

                new Float:newY = floatstr(inputtext);

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "UPDATE pickups SET y = %f WHERE id = %d",
                             newY,
                             Pickup[pickupIndex][DBID]
                            );
                mysql_tquery(Connection, szQuery);

                DestroyPickup(Pickup[pickupIndex][ID]);
                new pickupid = CreatePickup(Pickup[pickupIndex][ObjectID], 1, Pickup[pickupIndex][X], newY, Pickup[pickupIndex][Z], 0);

                if (pickupid == -1) {
                    SendWZMessage(playerid, COLOR_CRIMSON, "Error al crear el pickup en la nueva posicion.");
                    continue;
                }

                Pickup[pickupIndex][Y] = newY;
                Pickup[pickupIndex][ID] = pickupid;

                if (Pickup[pickupIndex][Type] == PICKUP_TYPE_PARACHUTE && IsValidDynamic3DTextLabel(Pickup[pickupIndex][LabelID])) {
                    Streamer_SetFloatData(STREAMER_TYPE_3D_TEXT_LABEL, Pickup[pickupIndex][LabelID], E_STREAMER_Y, newY);
                }

                SendWZMessage(playerid, COLOR_GREEN, "Coordenada Y actualizada correctamente.");
            }
            case 3: {
                format(szString, sizeof(szString), "Coordenada Z actual: %.2f\n\nIngresa la nueva coordenada Z:", Pickup[pickupIndex][Z]);
                if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Editar Z", szString, "Aceptar", "Cancelar", listitem, inputtext))
                    continue;

                new Float:newZ = floatstr(inputtext);

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "UPDATE pickups SET z = %f WHERE id = %d",
                             newZ,
                             Pickup[pickupIndex][DBID]
                            );
                mysql_tquery(Connection, szQuery);

                DestroyPickup(Pickup[pickupIndex][ID]);
                new pickupid = CreatePickup(Pickup[pickupIndex][ObjectID], 1, Pickup[pickupIndex][X], Pickup[pickupIndex][Y], newZ, 0);

                if (pickupid == -1) {
                    SendWZMessage(playerid, COLOR_CRIMSON, "Error al crear el pickup en la nueva posicion.");
                    continue;
                }

                Pickup[pickupIndex][Z] = newZ;
                Pickup[pickupIndex][ID] = pickupid;

                if (Pickup[pickupIndex][Type] == PICKUP_TYPE_PARACHUTE && IsValidDynamic3DTextLabel(Pickup[pickupIndex][LabelID])) {
                    Streamer_SetFloatData(STREAMER_TYPE_3D_TEXT_LABEL, Pickup[pickupIndex][LabelID], E_STREAMER_Z, newZ + 1.0);
                }

                SendWZMessage(playerid, COLOR_GREEN, "Coordenada Z actualizada correctamente.");
            }
            case 4: {
                if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, "Editar Tipo", "Ninguno\nParacaidas", "Elegir", "Cancelar", listitem, inputtext))
                    continue;

                new PickupType:newType = PickupType:listitem;

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "UPDATE pickups SET type = %d WHERE id = %d",
                             _:newType,
                             Pickup[pickupIndex][DBID]
                            );
                mysql_tquery(Connection, szQuery);

                Pickup[pickupIndex][Type] = newType;

                if (newType == PICKUP_TYPE_PARACHUTE) {
                    UpdatePickupLabel(pickupIndex);
                } else {
                    if (IsValidDynamic3DTextLabel(Pickup[pickupIndex][LabelID])) {
                        DestroyDynamic3DTextLabel(Pickup[pickupIndex][LabelID]);
                        Pickup[pickupIndex][LabelID] = Text3D:INVALID_3DTEXT_ID;
                    }
                }

                SendWZMessage(playerid, COLOR_GREEN, "Tipo de pickup actualizado correctamente.");
            }
            case 5: {
                new clanList[1024];
                if (!Pickup_FillClanList(playerid, clanList, sizeof clanList)) {
                    if (IsPlayerConnected(playerid))
                        SendWZMessage(playerid, COLOR_CRIMSON, "No hay clanes registrados en la base de datos.");
                    continue;
                }

                if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, "Seleccionar Clan", clanList, "Seleccionar", "Cancelar", listitem, inputtext))
                    continue;

                new gcount = PickupClanCount[playerid];
                if (listitem < 0 || listitem > gcount) {
                    SendWZMessage(playerid, COLOR_CRIMSON, "Seleccion invalida.");
                    continue;
                }

                pickupIndex = selectedPickup[playerid];
                if (pickupIndex == -1)
                    return 1;

                new newClanID = PickupClans[playerid][listitem];

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "UPDATE pickups SET clan_id = %d WHERE id = %d",
                             newClanID,
                             Pickup[pickupIndex][DBID]
                            );
                mysql_tquery(Connection, szQuery);

                Pickup[pickupIndex][ClanID] = newClanID;

                if (Pickup[pickupIndex][Type] == PICKUP_TYPE_PARACHUTE) {
                    UpdatePickupLabel(pickupIndex);
                }

                if (newClanID == 0) {
                    SendWZMessage(playerid, COLOR_GREEN, "Clan ID actualizado a ninguno (0).");
                } else {
                    format(szString, sizeof(szString), "Clan ID actualizado a %d.", newClanID);
                    SendWZMessage(playerid, COLOR_GREEN, szString);
                }
            }
            case 6: {
                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "DELETE FROM pickups WHERE id = %d",
                             Pickup[pickupIndex][DBID]
                            );
                mysql_tquery(Connection, szQuery);

                DestroyPickup(Pickup[pickupIndex][ID]);

                format(szString, sizeof(szString), "Pickup #%d eliminado.", Pickup[pickupIndex][DBID]);
                SendWZMessage(playerid, COLOR_CRIMSON, szString);

                if (IsValidDynamic3DTextLabel(Pickup[pickupIndex][LabelID])) {
                    DestroyDynamic3DTextLabel(Pickup[pickupIndex][LabelID]);
                }

                Pickup[pickupIndex][DBID] = 0;
                Pickup[pickupIndex][ID] = INVALID_PICKUP;
                Pickup[pickupIndex][ObjectID] = INVALID_OBJECT_ID;
                Pickup[pickupIndex][Type] = PICKUP_TYPE_NONE;
                Pickup[pickupIndex][X] = 0.0;
                Pickup[pickupIndex][Y] = 0.0;
                Pickup[pickupIndex][Z] = 0.0;
                Pickup[pickupIndex][LabelID] = Text3D:INVALID_3DTEXT_ID;

                selectedPickup[playerid] = -1;
                totalPickups--;
                return 1;
            }
        }
    }
}

stock ShowPickupsDialog(playerid) {
    yield 1;
    new list[1024];
    list[0] = EOS;
    
    new typeName[32];
    new count = 0;
    
    for (new i = 0; i < MAX_CUSTOM_PICKUPS; i++) {
        if (Pickup[i][ID] != INVALID_PICKUP) {
            switch (Pickup[i][Type]) {
                case PICKUP_TYPE_PARACHUTE: strcopy(typeName, "Paracaidas", sizeof(typeName));
                default: strcopy(typeName, "Desconocido", sizeof(typeName));
            }
            
            format(list, sizeof(list),
                   "%sPickup #%d - %s (Model: %d)\n",
                   list,
                   Pickup[i][DBID],
                   typeName,
                   Pickup[i][ObjectID]
                  );
            count++;
        }
    }
    
    if (count == 0) {
        return SendClientMessage(playerid, -1, "No hay pickups disponibles.");
    }

    new listitem, inputtext[128];
    if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, "Pickups", list, "Escoger", "Cerrar", listitem, inputtext))
        return 1;
    if (!IsPlayerConnected(playerid))
        return 1;

    new pickupIndex = -1;
    count = 0;

    for (new i = 0; i < MAX_CUSTOM_PICKUPS; i++) {
        if (Pickup[i][ID] != INVALID_PICKUP) {
            if (count == listitem) {
                pickupIndex = i;
                break;
            }
            count++;
        }
    }

    if (pickupIndex == -1)
        return 1;

    selectedPickup[playerid] = pickupIndex;
    ShowPickupEditMenu(playerid);
    return 1;
}

CMD:crearpickup(playerid, params[]) {
    if (Player[playerid][AdminLevel] < 3) return SendWZMessage(playerid, COLOR_CRIMSON, "Solo los administradores pueden crear pickups.");
    ResetPickupVariables(playerid);
    
    // get player position as default
    new Float:x, Float:y, Float:z;
    GetPlayerPos(playerid, x, y, z);
    TempPickup[playerid][X] = x;
    TempPickup[playerid][Y] = y;
    TempPickup[playerid][Z] = z;
    
    ShowPickupCreationTab(playerid);
    return 1;
}

stock ResetPickupVariables(playerid) {
    TempPickup[playerid][ObjectID] = 371; // default parachute model
    TempPickup[playerid][Type] = PICKUP_TYPE_PARACHUTE;
    TempPickup[playerid][X] = 0.0;
    TempPickup[playerid][Y] = 0.0;
    TempPickup[playerid][Z] = 0.0;
    TempPickup[playerid][ClanID] = 0;
    return 1;
}

stock ShowPickupCreationTab(playerid) {
    yield 1;
    new listitem, inputtext[128];

    for (;;) {
        new str[512];

        new typeStr[32];
        switch (TempPickup[playerid][Type]) {
            case PICKUP_TYPE_PARACHUTE: strcopy(typeStr, "Paracaidas", sizeof(typeStr));
            default: strcopy(typeStr, "{AAAAAA}(sin definir)", sizeof(typeStr));
        }

        format(str, sizeof(str),
               "Object ID\t%d\nTipo\t%s\nX\t%.2f\nY\t%.2f\nZ\t%.2f\nClan ID\t%d\nSiguiente",
               TempPickup[playerid][ObjectID],
               typeStr,
               TempPickup[playerid][X],
               TempPickup[playerid][Y],
               TempPickup[playerid][Z],
               TempPickup[playerid][ClanID]
              );

        if (!AwaitDialog(playerid, DIALOG_STYLE_TABLIST,
                    "Crear Pickup - Configura los datos",
                    str,
                    "Editar", "Cancelar",
                    listitem, inputtext))
        {
            if (IsPlayerConnected(playerid))
                ResetPickupVariables(playerid);
            return 1;
        }
        if (!IsPlayerConnected(playerid))
            return 1;

        switch (listitem) {
            case 0: {
                for (;;) {
                    format(szString, sizeof(szString), "Object ID actual: %d\n\nIngresa el nuevo Object ID:", TempPickup[playerid][ObjectID]);
                    if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Object ID", szString, "Aceptar", "Cancelar", listitem, inputtext))
                        break;

                    new objectID = strval(inputtext);
                    if (objectID < 0 || objectID > 20000) {
                        SendWZMessage(playerid, COLOR_CRIMSON, "Object ID invalido. Debe ser un numero entre 0 y 20000.");
                        continue;
                    }

                    TempPickup[playerid][ObjectID] = objectID;
                    break;
                }
            }
            case 1: {
                if (AwaitDialog(playerid, DIALOG_STYLE_LIST, "Tipo de Pickup", "Ninguno\nParacaidas", "Elegir", "Cancelar", listitem, inputtext))
                    TempPickup[playerid][Type] = PickupType:listitem;
            }
            case 2: {
                format(szString, sizeof(szString), "Coordenada X actual: %.2f\n\nIngresa la nueva coordenada X:", TempPickup[playerid][X]);
                if (AwaitDialog(playerid, DIALOG_STYLE_INPUT, "X", szString, "Aceptar", "Cancelar", listitem, inputtext))
                    TempPickup[playerid][X] = floatstr(inputtext);
            }
            case 3: {
                format(szString, sizeof(szString), "Coordenada Y actual: %.2f\n\nIngresa la nueva coordenada Y:", TempPickup[playerid][Y]);
                if (AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Y", szString, "Aceptar", "Cancelar", listitem, inputtext))
                    TempPickup[playerid][Y] = floatstr(inputtext);
            }
            case 4: {
                format(szString, sizeof(szString), "Coordenada Z actual: %.2f\n\nIngresa la nueva coordenada Z:", TempPickup[playerid][Z]);
                if (AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Z", szString, "Aceptar", "Cancelar", listitem, inputtext))
                    TempPickup[playerid][Z] = floatstr(inputtext);
            }
            case 5: {
                new clanList[1024];
                if (!Pickup_FillClanList(playerid, clanList, sizeof clanList)) {
                    if (IsPlayerConnected(playerid))
                        SendWZMessage(playerid, COLOR_CRIMSON, "No hay clanes registrados en la base de datos.");
                    continue;
                }

                if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, "Seleccionar Clan", clanList, "Seleccionar", "Cancelar", listitem, inputtext))
                    continue;

                new gcount = PickupClanCount[playerid];
                if (listitem < 0 || listitem > gcount) {
                    SendWZMessage(playerid, COLOR_CRIMSON, "Seleccion invalida.");
                    continue;
                }

                TempPickup[playerid][ClanID] = PickupClans[playerid][listitem];

                if (TempPickup[playerid][ClanID] == 0) {
                    SendWZMessage(playerid, COLOR_GREEN, "Clan seleccionado: Ninguno (0)");
                } else {
                    format(szString, sizeof(szString), "Clan seleccionado: ID %d", TempPickup[playerid][ClanID]);
                    SendWZMessage(playerid, COLOR_GREEN, szString);
                }
            }
            case 6: {
                if (!AwaitDialog(playerid, DIALOG_STYLE_MSGBOX, "Confirmar creacion", "Estas seguro que queres crear este pickup?", "Crear", "Cancelar", listitem, inputtext))
                    continue;

                if (TempPickup[playerid][ObjectID] <= 0) {
                    SendWZMessage(playerid, COLOR_CRIMSON, "Debes definir un Object ID valido.");
                    continue;
                }

                if (TempPickup[playerid][Type] == PICKUP_TYPE_NONE) {
                    SendWZMessage(playerid, COLOR_CRIMSON, "Debes seleccionar un tipo de pickup.");
                    continue;
                }

                new objectID = TempPickup[playerid][ObjectID];
                new PickupType:pickupType = TempPickup[playerid][Type];
                new Float:posX = TempPickup[playerid][X];
                new Float:posY = TempPickup[playerid][Y];
                new Float:posZ = TempPickup[playerid][Z];
                new clanID = TempPickup[playerid][ClanID];
                new activeBoundaryID = GetActiveBoundaryID();

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "INSERT INTO pickups (object_id, type, x, y, z, clan_id, boundary_id) VALUES (%d, %d, %f, %f, %f, %d, %d)",
                             objectID,
                             _:pickupType,
                             posX,
                             posY,
                             posZ,
                             clanID,
                             activeBoundaryID
                            );
                await mysql_aquery(Connection, szQuery);

                new insertId = cache_insert_id();

                new freeSlot = -1;
                for (new i = 0; i < MAX_CUSTOM_PICKUPS; i++) {
                    if (Pickup[i][ID] == INVALID_PICKUP) {
                        freeSlot = i;
                        break;
                    }
                }

                if (freeSlot == -1) {
                    if (IsPlayerConnected(playerid)) {
                        SendWZMessage(playerid, COLOR_CRIMSON, "Error: No hay slots libres para mas pickups.");
                        ResetPickupVariables(playerid);
                    }
                    return 1;
                }

                new pickupid = CreatePickup(objectID, 1, posX, posY, posZ, 0);

                if (pickupid == -1) {
                    if (IsPlayerConnected(playerid)) {
                        SendWZMessage(playerid, COLOR_CRIMSON, "Error: No se pudo crear el pickup en el juego.");
                        ResetPickupVariables(playerid);
                    }
                    return 1;
                }

                Pickup[freeSlot][DBID] = insertId;
                Pickup[freeSlot][ID] = pickupid;
                Pickup[freeSlot][ObjectID] = objectID;
                Pickup[freeSlot][Type] = pickupType;
                Pickup[freeSlot][X] = posX;
                Pickup[freeSlot][Y] = posY;
                Pickup[freeSlot][Z] = posZ;
                Pickup[freeSlot][ClanID] = clanID;
                Pickup[freeSlot][BoundaryID] = activeBoundaryID;
                Pickup[freeSlot][LabelID] = Text3D:INVALID_3DTEXT_ID;

                if (Pickup[freeSlot][Type] == PICKUP_TYPE_PARACHUTE) {
                    UpdatePickupLabel(freeSlot);
                }

                totalPickups++;

                if (IsPlayerConnected(playerid)) {
                    format(szString, sizeof(szString), "Pickup creado exitosamente (ID: %d).", insertId);
                    SendWZMessage(playerid, COLOR_GREEN, szString);
                    ResetPickupVariables(playerid);
                }
                return 1;
            }
        }
    }
}
