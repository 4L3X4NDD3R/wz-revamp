// ---------------------------------------------------------------------------
// Custom parachutes per clan.
//
// Same idea as custom_weapons.pwn: the parachute stays GTA's (weapon 46, the
// canopy GTA opens, sync and open.mp untouched) and a clan-specific model is drawn
// on top as SA-MP custom objects attached to the player, so everybody sees them:
//   * backpack: attached to the spine (slot CP_PACK_SLOT) while the player holds
//     the parachute or is parachuting;
//   * canopy: attached above the player (slot CP_CANOPY_SLOT) while the parachute
//     animation (library "PARACHUTE", PARA_*) plays, until the landing starts.
// Who counts as "of a clan with custom parachutes": the clan of the custom skin
// the player wears (GetClanCustomSkinClan), so warzone.asi can use the same rule
// without knowing players: the server sends it those skin ids (WZ-UI command 11)
// and it stops drawing GTA's own backpack (model 371, in AddWeaponModel) and canopy
// (object model 3131, found near the ped) only for peds wearing them.
//
// Data: table `clan_parachutes` (connection.pwn), one row per clan:
//   pack_name / canopy_name (models/<name>.dff/.txd) and the attach offsets of each
//   (tune in game with /paraedit pack|canopy). Rows need a restart.
// ---------------------------------------------------------------------------

#include <pp-hooks>

#define MAX_CUSTOM_PARACHUTES       (16)
#define CP_PACK_SLOT                (8)
#define CP_CANOPY_SLOT              (7)
#define CP_BONE_SPINE               (1)
#define CP_MODEL_PACK_BASE          (-6000)
#define CP_MODEL_CANOPY_BASE        (-6100)
#define CP_UPDATE_MS                (250)
#define CP_REATTACH_DELAY_MS        (1200)
#define WZ_UI_CMD_PARACHUTE_SKINS   (11)
#define CP_MAX_SKINS                (32)

enum E_CUSTOM_PARACHUTE
{
    CP_RowID,
    CP_ClanID,
    CP_PackModel,
    CP_CanopyModel,
    Float:CP_Pack[7],       // x, y, z, rx, ry, rz, scale
    Float:CP_Canopy[7]
}

new CustomParachutes[MAX_CUSTOM_PARACHUTES][E_CUSTOM_PARACHUTE];
new CustomParachuteCount = 0;

// Custom clan skins whose wearers use a custom parachute (sent to warzone.asi).
new CpSkins[CP_MAX_SKINS];
new CpSkinCount = 0;

// Row index each player's attached objects were built from (-1 = nothing attached).
new CpPackRow[MAX_PLAYERS];
new CpCanopyRow[MAX_PLAYERS];
new CpNextUpdate[MAX_PLAYERS];
new CpReattachAt[MAX_PLAYERS];

// ---------------------------------------------------------------------------
// Boot
// ---------------------------------------------------------------------------

stock CustomParachutes_RegisterModels()
{
    mysql_tquery(Connection,
        "SELECT `id`, `clan_id`, `pack_name`, `canopy_name`, \
         `pk_x`, `pk_y`, `pk_z`, `pk_rx`, `pk_ry`, `pk_rz`, `pk_s`, \
         `cn_x`, `cn_y`, `cn_z`, `cn_rx`, `cn_ry`, `cn_rz`, `cn_s` \
         FROM `clan_parachutes` ORDER BY `id`",
        "CustomParachutes_OnLoaded", "");
    return 1;
}

forward CustomParachutes_OnLoaded();
public CustomParachutes_OnLoaded()
{
    new rows = cache_num_rows();
    new pack[32], canopy[32], dff[40], txd[40];

    CustomParachuteCount = 0;
    for (new i = 0; i < rows && CustomParachuteCount < MAX_CUSTOM_PARACHUTES; i++)
    {
        new idx = CustomParachuteCount;
        new rowid;
        cache_get_value_name_int(i, "id", rowid);
        CustomParachutes[idx][CP_RowID] = rowid;
        cache_get_value_name_int(i, "clan_id", CustomParachutes[idx][CP_ClanID]);
        cache_get_value_name(i, "pack_name", pack);
        cache_get_value_name(i, "canopy_name", canopy);

        new const pk[7][] = {"pk_x", "pk_y", "pk_z", "pk_rx", "pk_ry", "pk_rz", "pk_s"};
        new const cn[7][] = {"cn_x", "cn_y", "cn_z", "cn_rx", "cn_ry", "cn_rz", "cn_s"};
        for (new k = 0; k < 7; k++)
        {
            cache_get_value_name_float(i, pk[k], CustomParachutes[idx][CP_Pack][k]);
            cache_get_value_name_float(i, cn[k], CustomParachutes[idx][CP_Canopy][k]);
        }

        CustomParachutes[idx][CP_PackModel] = CP_MODEL_PACK_BASE - rowid;
        CustomParachutes[idx][CP_CanopyModel] = CP_MODEL_CANOPY_BASE - rowid;

        format(dff, sizeof dff, "%s.dff", pack);
        format(txd, sizeof txd, "%s.txd", pack);
        if (!AddSimpleModel(-1, CW_BASE_OBJECT, CustomParachutes[idx][CP_PackModel], dff, txd))
        {
            printf("[custom_parachutes] failed to register the backpack of row %d (%s)", rowid, pack);
            continue;
        }
        format(dff, sizeof dff, "%s.dff", canopy);
        format(txd, sizeof txd, "%s.txd", canopy);
        if (!AddSimpleModel(-1, CW_BASE_OBJECT, CustomParachutes[idx][CP_CanopyModel], dff, txd))
        {
            printf("[custom_parachutes] failed to register the canopy of row %d (%s)", rowid, canopy);
            continue;
        }
        CustomParachuteCount++;
    }

    // Skins that count as "wears a custom parachute": every custom skin of those clans.
    CpSkinCount = 0;
    for (new s = 0; s < ClanSkinModelCount && CpSkinCount < CP_MAX_SKINS; s++)
    {
        if (CustomParachutes_RowOfClan(ClanSkinModels[s][CSM_ClanID]) >= 0)
            CpSkins[CpSkinCount++] = ClanSkinModels[s][CSM_SkinID];
    }

    printf("[custom_parachutes] registered %d clan parachutes, %d skins", CustomParachuteCount, CpSkinCount);
    return 1;
}

// ClanSkins_OnModelsLoaded runs first or later depending on the queries: rebuild the
// skin list again once a player connects if it was empty at boot.
stock CustomParachutes_RebuildSkins()
{
    CpSkinCount = 0;
    for (new s = 0; s < ClanSkinModelCount && CpSkinCount < CP_MAX_SKINS; s++)
    {
        if (CustomParachutes_RowOfClan(ClanSkinModels[s][CSM_ClanID]) >= 0)
            CpSkins[CpSkinCount++] = ClanSkinModels[s][CSM_SkinID];
    }
    return CpSkinCount;
}

stock CustomParachutes_RowOfClan(clanid)
{
    if (clanid <= 0)
        return -1;
    for (new i = 0; i < CustomParachuteCount; i++)
    {
        if (CustomParachutes[i][CP_ClanID] == clanid)
            return i;
    }
    return -1;
}

// Row for what the player wears: the clan of the custom skin on his back, or -1.
stock CustomParachutes_RowFor(playerid)
{
    if (CustomParachuteCount == 0)
        return -1;
    new clanid = GetClanCustomSkinClan(GetPlayerSkin(playerid));
    return CustomParachutes_RowOfClan(clanid);
}

// ---------------------------------------------------------------------------
// warzone.asi: which skins wear a custom parachute (so it hides GTA's own)
// ---------------------------------------------------------------------------

stock CustomParachutes_SendSkins(playerid)
{
    if (CpSkinCount == 0)
        CustomParachutes_RebuildSkins();
    new BitStream:bs = BS_New();
    BS_WriteValue(bs,
        PR_UINT8, WZ_UI_VERSION,
        PR_UINT8, WZ_UI_CMD_PARACHUTE_SKINS,
        PR_UINT8, CpSkinCount
    );
    for (new i = 0; i < CpSkinCount; i++)
    {
        BS_WriteValue(bs,
            PR_UINT8, CpSkins[i] & 0xFF,
            PR_UINT8, (CpSkins[i] >> 8) & 0xFF
        );
    }
    PR_SendRPC(bs, playerid, WZ_UI_RPC);
    BS_Delete(bs);
    return 1;
}

// ---------------------------------------------------------------------------
// Attaching
// ---------------------------------------------------------------------------

stock CustomParachutes_AttachPack(playerid, row)
{
    new Float:s = CustomParachutes[row][CP_Pack][6];
    if (s <= 0.0)
        s = 1.0;
    SetPlayerAttachedObject(playerid, CP_PACK_SLOT, CustomParachutes[row][CP_PackModel], CP_BONE_SPINE,
        CustomParachutes[row][CP_Pack][0], CustomParachutes[row][CP_Pack][1], CustomParachutes[row][CP_Pack][2],
        CustomParachutes[row][CP_Pack][3], CustomParachutes[row][CP_Pack][4], CustomParachutes[row][CP_Pack][5],
        s, s, s);
    CpPackRow[playerid] = row;
    return 1;
}

stock CustomParachutes_AttachCanopy(playerid, row)
{
    new Float:s = CustomParachutes[row][CP_Canopy][6];
    if (s <= 0.0)
        s = 1.0;
    SetPlayerAttachedObject(playerid, CP_CANOPY_SLOT, CustomParachutes[row][CP_CanopyModel], CP_BONE_SPINE,
        CustomParachutes[row][CP_Canopy][0], CustomParachutes[row][CP_Canopy][1], CustomParachutes[row][CP_Canopy][2],
        CustomParachutes[row][CP_Canopy][3], CustomParachutes[row][CP_Canopy][4], CustomParachutes[row][CP_Canopy][5],
        s, s, s);
    CpCanopyRow[playerid] = row;
    return 1;
}

stock CustomParachutes_Clear(playerid)
{
    if (CpPackRow[playerid] >= 0)
    {
        RemovePlayerAttachedObject(playerid, CP_PACK_SLOT);
        CpPackRow[playerid] = -1;
    }
    if (CpCanopyRow[playerid] >= 0)
    {
        RemovePlayerAttachedObject(playerid, CP_CANOPY_SLOT);
        CpCanopyRow[playerid] = -1;
    }
    return 1;
}

// true while the parachute is open or opening (animation library PARACHUTE, PARA_*
// except the landing ones).
stock CustomParachutes_IsParachuting(playerid)
{
    new lib[32], name[32];
    GetAnimationName(GetPlayerAnimationIndex(playerid), lib, sizeof lib, name, sizeof name);
    if (strcmp(lib, "PARACHUTE", true) != 0)
        return 0;
    if (strfind(name, "PARA_", true) != 0)
        return 0;
    if (strfind(name, "PARA_LAND", true) == 0)
        return 0;
    return 1;
}

stock CustomParachutes_HasParachute(playerid)
{
    new WEAPON:w, ammo;
    GetPlayerWeaponData(playerid, WEAPON_SLOT:11, w, ammo);
    return (_:w == 46 && ammo > 0);
}

stock CustomParachutes_Update(playerid)
{
    new row = CustomParachutes_RowFor(playerid);
    new PLAYER_STATE:pstate = GetPlayerState(playerid);
    new bool:alive = (pstate == PLAYER_STATE_ONFOOT);

    new bool:wantCanopy = (row >= 0 && alive && CustomParachutes_IsParachuting(playerid));
    // Backpack: while the parachute is the weapon in hand, and while it is open.
    new bool:wantPack = (row >= 0 && alive && (wantCanopy || (_:GetPlayerWeapon(playerid) == 46 && CustomParachutes_HasParachute(playerid))));

    if (wantPack)
    {
        if (CpPackRow[playerid] != row)
            CustomParachutes_AttachPack(playerid, row);
    }
    else if (CpPackRow[playerid] >= 0)
    {
        RemovePlayerAttachedObject(playerid, CP_PACK_SLOT);
        CpPackRow[playerid] = -1;
    }

    if (wantCanopy)
    {
        if (CpCanopyRow[playerid] != row)
            CustomParachutes_AttachCanopy(playerid, row);
    }
    else if (CpCanopyRow[playerid] >= 0)
    {
        RemovePlayerAttachedObject(playerid, CP_CANOPY_SLOT);
        CpCanopyRow[playerid] = -1;
    }

    // First use of a custom model on a client: it may not be loaded yet, attach again once.
    if ((wantPack || wantCanopy) && CpReattachAt[playerid] == 0)
        CpReattachAt[playerid] = GetTickCount() + CP_REATTACH_DELAY_MS;
    else if (!wantPack && !wantCanopy)
        CpReattachAt[playerid] = 0;
    if (CpReattachAt[playerid] != 0 && GetTickCount() >= CpReattachAt[playerid])
    {
        CpReattachAt[playerid] = -1;   // done for this use
        if (CpPackRow[playerid] >= 0)
            CustomParachutes_AttachPack(playerid, CpPackRow[playerid]);
        if (CpCanopyRow[playerid] >= 0)
            CustomParachutes_AttachCanopy(playerid, CpCanopyRow[playerid]);
    }
    return 1;
}

hook OnPlayerConnect(playerid)
{
    CpPackRow[playerid] = -1;
    CpCanopyRow[playerid] = -1;
    CpNextUpdate[playerid] = 0;
    CpReattachAt[playerid] = 0;
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    if (CustomParachuteCount > 0)
        CustomParachutes_SendSkins(playerid);
    // The skin may have changed: rebuild what is attached on the next update.
    CustomParachutes_Clear(playerid);
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    #pragma unused killerid, reason
    CustomParachutes_Clear(playerid);
    return 1;
}

hook OnPlayerUpdate(playerid)
{
    if (CustomParachuteCount == 0)
        return 1;
    new now = GetTickCount();
    if (now < CpNextUpdate[playerid])
        return 1;
    CpNextUpdate[playerid] = now + CP_UPDATE_MS;
    CustomParachutes_Update(playerid);
    return 1;
}

// ---------------------------------------------------------------------------
// /paraedit: tune the offsets of the clan parachute in game
// ---------------------------------------------------------------------------

new CpEditPart[MAX_PLAYERS];   // 0 = none, 1 = backpack, 2 = canopy
new CpEditRow[MAX_PLAYERS];

CMD:paraedit(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes permisos para usar este comando.");

    new row = CustomParachutes_RowFor(playerid);
    if (row < 0)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Usa la skin de un clan con paracaidas custom.");

    if (!strcmp(params, "pack", true))
    {
        CustomParachutes_AttachPack(playerid, row);
        CpEditPart[playerid] = 1;
        CpEditRow[playerid] = row;
        EditAttachedObject(playerid, CP_PACK_SLOT);
    }
    else if (!strcmp(params, "canopy", true))
    {
        CustomParachutes_AttachCanopy(playerid, row);
        CpEditPart[playerid] = 2;
        CpEditRow[playerid] = row;
        EditAttachedObject(playerid, CP_CANOPY_SLOT);
    }
    else
        return SendWZMessage(playerid, COLOR_CRIMSON, "Uso: /paraedit pack | canopy");

    SendWZMessage(playerid, COLOR_GREEN, "Ajusta la posicion y pulsa guardar. Se aplica a todo el clan.");
    return 1;
}

hook OnPlayerEditAttachedObject(playerid, EDIT_RESPONSE:response, index, modelid, boneid, Float:fOffsetX, Float:fOffsetY, Float:fOffsetZ, Float:fRotX, Float:fRotY, Float:fRotZ, Float:fScaleX, Float:fScaleY, Float:fScaleZ)
{
    #pragma unused modelid, boneid, fScaleY, fScaleZ
    if (index != CP_PACK_SLOT && index != CP_CANOPY_SLOT)
        return 1;

    new part = CpEditPart[playerid];
    new row = CpEditRow[playerid];
    CpEditPart[playerid] = 0;
    if (response != EDIT_RESPONSE_FINAL || part == 0 || row < 0 || Player[playerid][AdminLevel] < 3)
    {
        CpPackRow[playerid] = -1;      // put the saved position back on the next update
        CpCanopyRow[playerid] = -1;
        return 1;
    }

    new query[320];
    if (part == 1)
    {
        CustomParachutes[row][CP_Pack][0] = fOffsetX;
        CustomParachutes[row][CP_Pack][1] = fOffsetY;
        CustomParachutes[row][CP_Pack][2] = fOffsetZ;
        CustomParachutes[row][CP_Pack][3] = fRotX;
        CustomParachutes[row][CP_Pack][4] = fRotY;
        CustomParachutes[row][CP_Pack][5] = fRotZ;
        CustomParachutes[row][CP_Pack][6] = fScaleX;
        mysql_format(Connection, query, sizeof query,
            "UPDATE `clan_parachutes` SET `pk_x`=%f, `pk_y`=%f, `pk_z`=%f, `pk_rx`=%f, `pk_ry`=%f, `pk_rz`=%f, `pk_s`=%f WHERE `id`=%d",
            fOffsetX, fOffsetY, fOffsetZ, fRotX, fRotY, fRotZ, fScaleX, CustomParachutes[row][CP_RowID]);
    }
    else
    {
        CustomParachutes[row][CP_Canopy][0] = fOffsetX;
        CustomParachutes[row][CP_Canopy][1] = fOffsetY;
        CustomParachutes[row][CP_Canopy][2] = fOffsetZ;
        CustomParachutes[row][CP_Canopy][3] = fRotX;
        CustomParachutes[row][CP_Canopy][4] = fRotY;
        CustomParachutes[row][CP_Canopy][5] = fRotZ;
        CustomParachutes[row][CP_Canopy][6] = fScaleX;
        mysql_format(Connection, query, sizeof query,
            "UPDATE `clan_parachutes` SET `cn_x`=%f, `cn_y`=%f, `cn_z`=%f, `cn_rx`=%f, `cn_ry`=%f, `cn_rz`=%f, `cn_s`=%f WHERE `id`=%d",
            fOffsetX, fOffsetY, fOffsetZ, fRotX, fRotY, fRotZ, fScaleX, CustomParachutes[row][CP_RowID]);
    }
    mysql_tquery(Connection, query, "", "");

    foreach (new i : Player)
    {
        if (CpPackRow[i] == row)
            CpPackRow[i] = -1;
        if (CpCanopyRow[i] == row)
            CpCanopyRow[i] = -1;
    }
    SendWZMessage(playerid, COLOR_GREEN, "Posicion guardada.");
    return 1;
}
