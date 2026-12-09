// ---------------------------------------------------------------------------
// Custom vehicles with their own model ids (prototype).
//
// open.mp only knows vehicles 400-611, so a custom vehicle is created with its
// parent model (e.g. a Sultan, 560): sync, damage and the anticheat stay normal.
// Players' warzone.asi registers the custom models as new GTA model ids, copied
// from the parent (see warzone-client/src/vehicles.rs):
//   * on the first spawn we send the list (WZ-UI command 5: id, parent, file name).
//     Not on connect: loading several MB of models during the connection, while
//     omp-cef starts, left the game stuck until ESC;
//   * the asi answers which ids it registered (RPC WZ_VEHICLES_READY_RPC);
//   * when open.mp streams one of those vehicles in for that player, the
//     outgoing RPC (WorldVehicleAdd, 164) gets the custom model id instead of the
//     parent. Players whose asi did not confirm keep seeing the parent model.
//
// Files: server/models/<name>.dff and <name>.txd, registered as artwork
// (AddSimpleModel, id CV_ARTWORK_BASE - row id) only so 0.3.DL downloads them on
// connect, like skins; no object ever uses that id. The asi finds them in the
// 0.3.DL cache by their CRC32 (columns dff_crc / txd_crc, printed by
// server/scripts/vehicles/vehicle_files.py --check) and falls back to
// models/wz_vehicles/<name>.dff/.txd in the GTA folder.
// Data: table `custom_vehicles` (connection.pwn); model id = CV_MODEL_BASE + id - 1.
//   handling: a handling.cfg car line (as in the mod's readme); sent with WZ-UI
//             command 6 and applied by the asi to every vehicle of that model.
//   colors:   "c1,c2 c1,c2 ..." pairs (the mod's carcols.dat line without the
//             name); a vehicle created without colours picks one of them.
// New rows need a server restart.
// ---------------------------------------------------------------------------

#include <pp-hooks>

#define MAX_CUSTOM_VEHICLES         (64)
// First of the free GTA model ids 15065-15999 (checked against every .ide).
#define CV_MODEL_BASE               (15065)
#define CV_MODEL_LAST               (15999)
#define WZ_UI_CMD_CUSTOM_VEHICLES   (5)
#define WZ_UI_CMD_VEHICLE_HANDLING  (6)
#define CV_MAX_COLOUR_PAIRS         (8)
// Artwork ids for the download-only registration (custom weapons use -2000 - id).
#define CV_ARTWORK_BASE             (-3000)
#define CV_ARTWORK_BASE_OBJECT      (19379)
// warzone.asi -> server: u8 version (1), u8 count, u16 model id x count.
const WZ_VEHICLES_READY_RPC = 226;
#define WZ_VEHICLES_READY_VERSION   (1)
// SA-MP / open.mp RPC that streams a vehicle in: u16 vehicle id, u32 model id, ...
const RPC_WORLD_VEHICLE_ADD = 164;

enum E_CUSTOM_VEHICLE
{
    CV_RowID,
    CV_ModelID,
    CV_Parent,
    CV_Name[20],
    CV_Nickname[32],
    CV_Handling[256],
    CV_Colours[CV_MAX_COLOUR_PAIRS * 2],
    CV_ColourPairs,
    CV_DffCrc,
    CV_TxdCrc
}

new CustomVehicles[MAX_CUSTOM_VEHICLES][E_CUSTOM_VEHICLE];
new CustomVehicleCount = 0;

// Custom vehicle index of each vehicle id (-1 = normal vehicle).
new CvOfVehicle[MAX_VEHICLES] = { -1, ... };
// Which custom indexes each player's asi registered (bit per index, 64 max).
new CvReady[MAX_PLAYERS][2];

// ---------------------------------------------------------------------------
// Boot
// ---------------------------------------------------------------------------

stock CustomVehicles_Load()
{
    mysql_tquery(Connection,
        "SELECT `id`, `name`, `nickname`, `parent_model`, `handling`, `colors`, `dff_crc`, `txd_crc` FROM `custom_vehicles` ORDER BY `id`",
        "CustomVehicles_OnLoaded", "");
    return 1;
}

forward CustomVehicles_OnLoaded();
public CustomVehicles_OnLoaded()
{
    new rows = cache_num_rows();
    CustomVehicleCount = 0;
    for (new i = 0; i < rows && CustomVehicleCount < MAX_CUSTOM_VEHICLES; i++)
    {
        new idx = CustomVehicleCount, rowid, parent;
        cache_get_value_name_int(i, "id", rowid);
        cache_get_value_name_int(i, "parent_model", parent);
        cache_get_value_name(i, "name", CustomVehicles[idx][CV_Name], 20);
        cache_get_value_name(i, "nickname", CustomVehicles[idx][CV_Nickname], 32);
        new bool:isNull;
        cache_is_value_name_null(i, "handling", isNull);
        if (isNull)
            CustomVehicles[idx][CV_Handling][0] = '\0';
        else
            cache_get_value_name(i, "handling", CustomVehicles[idx][CV_Handling], 256);
        new colours[96];
        cache_is_value_name_null(i, "colors", isNull);
        if (isNull)
            colours[0] = '\0';
        else
            cache_get_value_name(i, "colors", colours);
        CustomVehicles[idx][CV_ColourPairs] = CustomVehicles_ParseColours(idx, colours);
        new crc[12];
        cache_is_value_name_null(i, "dff_crc", isNull);
        crc[0] = '\0';
        if (!isNull)
            cache_get_value_name(i, "dff_crc", crc);
        CustomVehicles[idx][CV_DffCrc] = CustomVehicles_ParseHex(crc);
        cache_is_value_name_null(i, "txd_crc", isNull);
        crc[0] = '\0';
        if (!isNull)
            cache_get_value_name(i, "txd_crc", crc);
        CustomVehicles[idx][CV_TxdCrc] = CustomVehicles_ParseHex(crc);

        new model = CV_MODEL_BASE + rowid - 1;
        if (rowid < 1 || model > CV_MODEL_LAST || parent < 400 || parent > 611)
        {
            printf("[custom_vehicles] skipping row %d (model %d, parent %d)", rowid, model, parent);
            continue;
        }
        CustomVehicles[idx][CV_RowID] = rowid;
        CustomVehicles[idx][CV_ModelID] = model;
        CustomVehicles[idx][CV_Parent] = parent;

        // Download-only artwork so every player gets the files (see header).
        new dff[32], txd[32];
        format(dff, sizeof dff, "%s.dff", CustomVehicles[idx][CV_Name]);
        format(txd, sizeof txd, "%s.txd", CustomVehicles[idx][CV_Name]);
        if (!AddSimpleModel(-1, CV_ARTWORK_BASE_OBJECT, CV_ARTWORK_BASE - rowid, dff, txd))
            printf("[custom_vehicles] %s: could not register the files for download (missing in models/?)", CustomVehicles[idx][CV_Name]);
        else if (CustomVehicles[idx][CV_DffCrc] == 0 || CustomVehicles[idx][CV_TxdCrc] == 0)
            printf("[custom_vehicles] %s: dff_crc / txd_crc empty, players will only use models/wz_vehicles", CustomVehicles[idx][CV_Name]);
        CustomVehicleCount++;
    }
    printf("[custom_vehicles] loaded %d custom vehicles", CustomVehicleCount);
    return 1;
}

// "0x3C344908" (or without 0x) -> 32-bit value; 0 if empty or invalid.
stock CustomVehicles_ParseHex(const text[])
{
    new i = 0, value = 0;
    if (text[0] == '0' && (text[1] == 'x' || text[1] == 'X'))
        i = 2;
    for (; text[i] != '\0'; i++)
    {
        new ch = text[i], digit;
        if (ch >= '0' && ch <= '9') digit = ch - '0';
        else if (ch >= 'a' && ch <= 'f') digit = ch - 'a' + 10;
        else if (ch >= 'A' && ch <= 'F') digit = ch - 'A' + 10;
        else return 0;
        value = (value << 4) | digit;
    }
    return value;
}

// "6,0 1,0 3,0" -> pairs in CV_Colours. Returns how many pairs were read.
stock CustomVehicles_ParseColours(idx, const text[])
{
    new pairs = 0, value = 0, digits = 0, slot = 0;
    for (new i = 0; ; i++)
    {
        new ch = text[i];
        if (ch >= '0' && ch <= '9')
        {
            value = value * 10 + (ch - '0');
            digits++;
            continue;
        }
        if (digits > 0 && pairs < CV_MAX_COLOUR_PAIRS)
        {
            CustomVehicles[idx][CV_Colours][pairs * 2 + slot] = value;
            if (slot == 1)
                pairs++;
            slot = 1 - slot;
        }
        value = 0;
        digits = 0;
        if (ch == '\0')
            break;
    }
    return pairs;
}

stock CustomVehicles_IndexByRow(rowid)
{
    for (new i = 0; i < CustomVehicleCount; i++)
    {
        if (CustomVehicles[i][CV_RowID] == rowid)
            return i;
    }
    return -1;
}

// ---------------------------------------------------------------------------
// asi handshake
// ---------------------------------------------------------------------------

stock CustomVehicles_SendList(playerid)
{
    if (CustomVehicleCount == 0)
        return 0;
    new BitStream:bs = BS_New();
    BS_WriteValue(bs, PR_UINT8, WZ_UI_VERSION, PR_UINT8, WZ_UI_CMD_CUSTOM_VEHICLES, PR_UINT8, CustomVehicleCount);
    for (new i = 0; i < CustomVehicleCount; i++)
    {
        new model = CustomVehicles[i][CV_ModelID], parent = CustomVehicles[i][CV_Parent];
        new len = strlen(CustomVehicles[i][CV_Name]);
        BS_WriteValue(bs,
            PR_UINT8, model & 0xFF, PR_UINT8, (model >> 8) & 0xFF,
            PR_UINT8, parent & 0xFF, PR_UINT8, (parent >> 8) & 0xFF,
            PR_UINT8, len);
        for (new c = 0; c < len; c++)
            BS_WriteValue(bs, PR_UINT8, CustomVehicles[i][CV_Name][c]);
    }
    // Trailer (older asi versions ignore it): u32 dff CRC, u32 txd CRC per vehicle.
    for (new i = 0; i < CustomVehicleCount; i++)
    {
        new d = CustomVehicles[i][CV_DffCrc], t = CustomVehicles[i][CV_TxdCrc];
        BS_WriteValue(bs,
            PR_UINT8, d & 0xFF, PR_UINT8, (d >>> 8) & 0xFF, PR_UINT8, (d >>> 16) & 0xFF, PR_UINT8, (d >>> 24) & 0xFF,
            PR_UINT8, t & 0xFF, PR_UINT8, (t >>> 8) & 0xFF, PR_UINT8, (t >>> 16) & 0xFF, PR_UINT8, (t >>> 24) & 0xFF);
    }
    PR_SendRPC(bs, playerid, WZ_UI_RPC);
    BS_Delete(bs);

    // Command 6, one per model with its own handling line.
    for (new i = 0; i < CustomVehicleCount; i++)
    {
        new len = strlen(CustomVehicles[i][CV_Handling]);
        if (len == 0 || len > 255)
            continue;
        new model = CustomVehicles[i][CV_ModelID];
        new BitStream:hs = BS_New();
        BS_WriteValue(hs, PR_UINT8, WZ_UI_VERSION, PR_UINT8, WZ_UI_CMD_VEHICLE_HANDLING,
            PR_UINT8, model & 0xFF, PR_UINT8, (model >> 8) & 0xFF, PR_UINT8, len);
        for (new c = 0; c < len; c++)
            BS_WriteValue(hs, PR_UINT8, CustomVehicles[i][CV_Handling][c]);
        PR_SendRPC(hs, playerid, WZ_UI_RPC);
        BS_Delete(hs);
    }
    return 1;
}

// Never call stocks inside a Pawn.RakNet handler (corrupts the AMX stack, see
// launcher_auth.pwn): only natives and array writes here.
ICustomRPC:WZ_VEHICLES_READY_RPC(playerid, BitStream:bs)
{
    new version = 0, count = 0;
    BS_ReadUint8(bs, version);
    BS_ReadUint8(bs, count);
    if (version != WZ_VEHICLES_READY_VERSION)
        return 1;
    CvReady[playerid][0] = 0;
    CvReady[playerid][1] = 0;
    for (new k = 0; k < count; k++)
    {
        new lo = 0, hi = 0;
        BS_ReadUint8(bs, lo);
        BS_ReadUint8(bs, hi);
        new model = lo | (hi << 8);
        for (new i = 0; i < CustomVehicleCount; i++)
        {
            if (CustomVehicles[i][CV_ModelID] == model)
                CvReady[playerid][i >> 5] |= (1 << (i & 31));
        }
    }
    SetTimerEx("CustomVehicles_ReadyDeferred", 0, false, "ii", playerid, count);
    return 1;
}

forward CustomVehicles_ReadyDeferred(playerid, count);
public CustomVehicles_ReadyDeferred(playerid, count)
{
    printf("[custom_vehicles] player %d registered %d/%d custom vehicles", playerid, count, CustomVehicleCount);
    return 1;
}

// Swap the parent model for the custom one in the stream-in message, but only
// for players whose asi registered that model. Natives and arrays only.
ORPC:RPC_WORLD_VEHICLE_ADD(playerid, BitStream:bs)
{
    if (CustomVehicleCount == 0)
        return 1;
    new vehicleid = 0;
    BS_ReadUint16(bs, vehicleid);
    if (vehicleid <= 0 || vehicleid >= MAX_VEHICLES)
        return 1;
    new idx = CvOfVehicle[vehicleid];
    if (idx < 0 || idx >= CustomVehicleCount)
        return 1;
    if (!(CvReady[playerid][idx >> 5] & (1 << (idx & 31))))
        return 1;
    if (GetVehicleModel(vehicleid) != CustomVehicles[idx][CV_Parent])
    {
        CvOfVehicle[vehicleid] = -1;   // the id was reused by another vehicle
        return 1;
    }
    // SetWriteOffset also moves the end of the message: put it back afterwards.
    new total = 0;
    BS_GetWriteOffset(bs, total);
    BS_SetWriteOffset(bs, 16);
    BS_WriteValue(bs, PR_UINT32, CustomVehicles[idx][CV_ModelID]);
    BS_SetWriteOffset(bs, total);
    return 1;
}

// ---------------------------------------------------------------------------
// Creating them
// ---------------------------------------------------------------------------

// Creates custom vehicle `idx` (index in CustomVehicles). Returns the vehicle id or INVALID_VEHICLE_ID.
stock CustomVehicles_Create(idx, Float:x, Float:y, Float:z, Float:angle, colour1 = -1, colour2 = -1, respawn = -1)
{
    if (idx < 0 || idx >= CustomVehicleCount)
        return INVALID_VEHICLE_ID;
    // No colours given: one of the car's own pairs (its carcols line).
    if (colour1 == -1 && colour2 == -1 && CustomVehicles[idx][CV_ColourPairs] > 0)
    {
        new pick = random(CustomVehicles[idx][CV_ColourPairs]);
        colour1 = CustomVehicles[idx][CV_Colours][pick * 2];
        colour2 = CustomVehicles[idx][CV_Colours][pick * 2 + 1];
    }
    new vehicleid = CreateVehicle(CustomVehicles[idx][CV_Parent], x, y, z, angle, colour1, colour2, respawn);
    if (vehicleid != INVALID_VEHICLE_ID && vehicleid > 0 && vehicleid < MAX_VEHICLES)
        CvOfVehicle[vehicleid] = idx;
    return vehicleid;
}

// Name of a custom vehicle for the HUD (its nickname, or its file name); 0 = not a custom one.
// Called from hud_cef.pwn, included earlier: no tag, no forward.
stock CustomVehicles_HudName(vehicleid, dest[], len)
{
    if (vehicleid <= 0 || vehicleid >= MAX_VEHICLES)
        return 0;
    new idx = CvOfVehicle[vehicleid];
    if (idx < 0 || idx >= CustomVehicleCount)
        return 0;
    if (CustomVehicles[idx][CV_Nickname][0] != '\0')
        strcopy(dest, CustomVehicles[idx][CV_Nickname], len);
    else
        strcopy(dest, CustomVehicles[idx][CV_Name], len);
    return 1;
}

// Admin: /cvcrear [id de custom_vehicles]
CMD:cvcrear(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes permisos para usar este comando.");
    new rowid;
    if (sscanf(params, "i", rowid))
        return SendWZMessage(playerid, COLOR_CRIMSON, "Uso: /cvcrear [id de custom_vehicles]");
    new idx = CustomVehicles_IndexByRow(rowid);
    if (idx < 0)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Ese vehiculo custom no existe (o el server no lo cargo).");

    new Float:x, Float:y, Float:z, Float:a;
    GetPlayerPos(playerid, x, y, z);
    GetPlayerFacingAngle(playerid, a);
    x += 4.0 * floatsin(-a, degrees);
    y += 4.0 * floatcos(-a, degrees);
    // Half a metre above the player left some cars inside the ground (the player could
    // not get out), and a parked vehicle does not fall, so a fixed height leaves it
    // floating. Put its centre half its height (the parent's size) above the ground
    // under that point, plus a small margin.
    new Float:ground, Float:sx, Float:sy, Float:sz;
    GetVehicleModelInfo(CustomVehicles[idx][CV_Parent], VEHICLE_MODEL_INFO_SIZE, sx, sy, sz);
    if (CA_FindZ_For2DCoord(x, y, ground) && ground > z - 3.0 && ground < z + 3.0)
        z = ground + sz * 0.5 + 0.2;
    else
        z += 0.5;
    new vehicleid = CustomVehicles_Create(idx, x, y, z, a + 90.0);
    if (vehicleid == INVALID_VEHICLE_ID)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No se pudo crear el vehiculo.");
    SetVehicleVirtualWorld(vehicleid, GetPlayerVirtualWorld(playerid));
    LinkVehicleToInterior(vehicleid, GetPlayerInterior(playerid));

    new msg[128];
    new ready = (CvReady[playerid][idx >> 5] & (1 << (idx & 31))) != 0;
    format(msg, sizeof msg, "Creaste %s (vehiculo %d, modelo %d). Tu cliente %s.",
        CustomVehicles[idx][CV_Nickname], vehicleid, CustomVehicles[idx][CV_ModelID],
        ready ? "lo tiene registrado" : "NO lo registro: vas a ver el modelo base");
    SendWZMessage(playerid, COLOR_GREEN, msg);
    return 1;
}

// ---------------------------------------------------------------------------
// Player lifecycle
// ---------------------------------------------------------------------------

new bool:CvListSent[MAX_PLAYERS];

hook OnPlayerConnect(playerid)
{
    CvReady[playerid][0] = 0;
    CvReady[playerid][1] = 0;
    CvListSent[playerid] = false;
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    // Once logged in and in game; again on later spawns only if the asi never answered.
    if (CustomVehicleCount > 0 && (!CvListSent[playerid] || (CvReady[playerid][0] == 0 && CvReady[playerid][1] == 0)))
    {
        CustomVehicles_SendList(playerid);
        CvListSent[playerid] = true;
    }
    return 1;
}
