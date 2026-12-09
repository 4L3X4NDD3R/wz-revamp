#define MAX_CLAN_SKIN_MODELS       256
#define MAX_SKINS_PER_CLAN         20
#define CLAN_SKIN_FALLBACK         287
#define CLAN_SKIN_REQ_NONE         0
#define CLAN_SKIN_REQ_RANK         1
#define CLAN_SKIN_REQ_SUBDIVISION  2

enum E_CLAN_SKIN_DATA
{
    ClanID,
    SkinBase
}

new ClanSkinData[MAX_CLANS][E_CLAN_SKIN_DATA];
new TotalClansLoaded = 0;

enum E_CLAN_SKIN_MODEL
{
    CSM_SkinID,
    CSM_ClanID
}

new ClanSkinModels[MAX_CLAN_SKIN_MODELS][E_CLAN_SKIN_MODEL];
new ClanSkinModelCount = 0;

enum E_PLAYER_CLAN_SKIN
{
    PCS_SkinID,
    PCS_Nickname[32],
    PCS_Requisite,
    PCS_RequisiteID,
    PCS_RankLevel,
    PCS_RankName[32],
    PCS_SubAcronym[10]
}

new PlayerClanSkins[MAX_PLAYERS][MAX_SKINS_PER_CLAN][E_PLAYER_CLAN_SKIN];
new PlayerClanSkinCount[MAX_PLAYERS];
new PlayerClanSkinsClan[MAX_PLAYERS];

stock bool:IsSkinAllowedForClan(playerid, skinid)
{
    new baseSkin = PlayerClan[playerid][ClanSkin];

    if (baseSkin <= 0)
        return false;

    return (skinid >= baseSkin - 5 && skinid <= baseSkin + 5);
}

stock bool:IsSkinReservedByOtherClan(playerid, skinid)
{
    new playerClanID = PlayerClan[playerid][ClanID];

    for (new i = 0; i < TotalClansLoaded; i++)
    {
        if (ClanSkinData[i][ClanID] == playerClanID)
            continue;

        new baseSkin = ClanSkinData[i][SkinBase];
        if (baseSkin <= 0)
            continue;

        if (skinid >= baseSkin - 5 && skinid <= baseSkin + 5)
            return true;
    }

    return false;
}

forward LoadAllClansFromDatabase();
public LoadAllClansFromDatabase()
{
    if (Connection == MYSQL_INVALID_HANDLE)
    {
        printf("[clans] database not ready, retry in 1s");
        SetTimer("LoadAllClansFromDatabase", 1000, false);
        return 1;
    }

    yield 1;
    await mysql_aquery(Connection, "SELECT id, skin FROM clans WHERE skin > 0");
    ApplyLoadedClanSkins();
    return 1;
}

stock ApplyLoadedClanSkins()
{
    new rows = cache_num_rows();
    TotalClansLoaded = 0;

    if (rows == 0)
    {
        printf("[clans] no clans with skins in database");
        return 1;
    }

    printf("[clans] loading %d clans from database", rows);

    for (new i = 0; i < rows && i < MAX_CLANS; i++)
    {
        cache_get_value_name_int(i, "id", ClanSkinData[i][ClanID]);
        cache_get_value_name_int(i, "skin", ClanSkinData[i][SkinBase]);
        TotalClansLoaded++;
    }

    printf("[clans] loaded %d clans", TotalClansLoaded);
    return 1;
}

hook OnGameModeInit()
{
    SetTimer("LoadAllClansFromDatabase", 1000, false);
    return 1;
}

// ---------------------------------------------------------------------------
// Custom clan models (open.mp artwork). Files live in models/<name>.dff/.txd.
// Models are registered once at boot; new rows require a server restart.
// ---------------------------------------------------------------------------

stock ClanSkins_RegisterModels()
{
    // open.mp only accepts custom model ids 20001..30000, so ids start at 20001.
    mysql_tquery(Connection,
        "UPDATE `skins_clan` SET `skin_id` = 20000 + `id` WHERE `skin_id` IS NULL OR `skin_id` < 20001", "", "");
    mysql_tquery(Connection,
        "SELECT `clan_id`, `name`, `skin_id`, `base_skin` FROM `skins_clan` \
         WHERE `skin_id` IS NOT NULL ORDER BY `skin_id`",
        "ClanSkins_OnModelsLoaded", "");
    return 1;
}

forward ClanSkins_OnModelsLoaded();
public ClanSkins_OnModelsLoaded()
{
    new rows = cache_num_rows();
    new name[32], dff[40], txd[40];
    new skinid, baseSkin, clanid;

    ClanSkinModelCount = 0;

    for (new i = 0; i < rows; i++)
    {
        if (ClanSkinModelCount >= MAX_CLAN_SKIN_MODELS)
        {
            printf("[clan_skins] model limit reached (%d)", MAX_CLAN_SKIN_MODELS);
            break;
        }

        cache_get_value_name_int(i, "clan_id", clanid);
        cache_get_value_name(i, "name", name);
        cache_get_value_name_int(i, "skin_id", skinid);
        cache_get_value_name_int(i, "base_skin", baseSkin);

        format(dff, sizeof dff, "%s.dff", name);
        format(txd, sizeof txd, "%s.txd", name);

        if (!AddCharModel(baseSkin, skinid, dff, txd))
        {
            printf("[clan_skins] failed to register %d (%s)", skinid, name);
            continue;
        }

        ClanSkinModels[ClanSkinModelCount][CSM_SkinID] = skinid;
        ClanSkinModels[ClanSkinModelCount][CSM_ClanID] = clanid;
        ClanSkinModelCount++;
    }

    printf("[clan_skins] registered %d models", ClanSkinModelCount);
    return 1;
}

stock GetClanCustomSkinClan(skinid)
{
    for (new i = 0; i < ClanSkinModelCount; i++)
    {
        if (ClanSkinModels[i][CSM_SkinID] == skinid)
            return ClanSkinModels[i][CSM_ClanID];
    }
    return 0;
}

stock IsClanCustomSkin(skinid)
{
    return GetClanCustomSkinClan(skinid) > 0;
}

stock IsVanillaSkinID(skinid)
{
    return (skinid >= 0 && skinid <= 311);
}

// ---------------------------------------------------------------------------
// Per-player list and requisites
// ---------------------------------------------------------------------------

stock ClanSkins_FormatListQuery(dest[], len, clanid)
{
    mysql_format(Connection, dest, len,
        "SELECT s.skin_id, s.skin_nickname, s.requisite, s.requisite_id, \
         r.level AS rank_level, r.name AS rank_name, d.acronym AS sub_acronym \
         FROM skins_clan s \
         LEFT JOIN clan_ranks r ON s.requisite = 'rank' AND r.id = s.requisite_id AND r.clan_id = s.clan_id \
         LEFT JOIN clan_subdivisions d ON s.requisite = 'subdivision' AND d.id = s.requisite_id AND d.clan_id = s.clan_id \
         WHERE s.clan_id = %d AND s.skin_id IS NOT NULL ORDER BY s.id",
        clanid);
    return 1;
}

stock ClanSkins_ReadPlayerList(playerid, clanid)
{
    new rows = cache_num_rows();
    new count = 0;
    new req[16], skinid, bool:isNull;

    for (new i = 0; i < rows && count < MAX_SKINS_PER_CLAN; i++)
    {
        cache_get_value_name_int(i, "skin_id", skinid);
        if (GetClanCustomSkinClan(skinid) != clanid)
            continue;

        PlayerClanSkins[playerid][count][PCS_SkinID] = skinid;
        cache_get_value_name(i, "skin_nickname", PlayerClanSkins[playerid][count][PCS_Nickname], 32);

        cache_get_value_name(i, "requisite", req);
        if (!strcmp(req, "rank", true))
            PlayerClanSkins[playerid][count][PCS_Requisite] = CLAN_SKIN_REQ_RANK;
        else if (!strcmp(req, "subdivision", true))
            PlayerClanSkins[playerid][count][PCS_Requisite] = CLAN_SKIN_REQ_SUBDIVISION;
        else
            PlayerClanSkins[playerid][count][PCS_Requisite] = CLAN_SKIN_REQ_NONE;

        PlayerClanSkins[playerid][count][PCS_RequisiteID] = 0;
        cache_is_value_name_null(i, "requisite_id", isNull);
        if (!isNull)
            cache_get_value_name_int(i, "requisite_id", PlayerClanSkins[playerid][count][PCS_RequisiteID]);

        // -1 marks a deleted rank: the skin stays locked
        PlayerClanSkins[playerid][count][PCS_RankLevel] = -1;
        PlayerClanSkins[playerid][count][PCS_RankName][0] = EOS;
        cache_is_value_name_null(i, "rank_level", isNull);
        if (!isNull)
        {
            cache_get_value_name_int(i, "rank_level", PlayerClanSkins[playerid][count][PCS_RankLevel]);
            cache_get_value_name(i, "rank_name", PlayerClanSkins[playerid][count][PCS_RankName], 32);
        }

        PlayerClanSkins[playerid][count][PCS_SubAcronym][0] = EOS;
        cache_is_value_name_null(i, "sub_acronym", isNull);
        if (!isNull)
            cache_get_value_name(i, "sub_acronym", PlayerClanSkins[playerid][count][PCS_SubAcronym], 10);

        count++;
    }

    PlayerClanSkinCount[playerid] = count;
    PlayerClanSkinsClan[playerid] = clanid;
    return count;
}

stock ClanSkins_LoadForPlayer(playerid)
{
    PlayerClanSkinCount[playerid] = 0;
    PlayerClanSkinsClan[playerid] = 0;

    new clanid = PlayerClan[playerid][ClanID];
    if (clanid <= 0)
    {
        ClanSkins_ValidatePlayerSkin(playerid);
        return 1;
    }

    new query[768];
    ClanSkins_FormatListQuery(query, sizeof query, clanid);
    mysql_tquery(Connection, query, "ClanSkins_OnPlayerListLoaded", "ii", playerid, clanid);
    return 1;
}

forward ClanSkins_OnPlayerListLoaded(playerid, clanid);
public ClanSkins_OnPlayerListLoaded(playerid, clanid)
{
    if (!IsPlayerConnected(playerid) || PlayerClan[playerid][ClanID] != clanid)
        return 1;

    ClanSkins_ReadPlayerList(playerid, clanid);
    ClanSkins_ValidatePlayerSkin(playerid);
    return 1;
}

stock ClanSkins_FindIndex(playerid, skinid)
{
    if (PlayerClanSkinsClan[playerid] != PlayerClan[playerid][ClanID])
        return -1;

    for (new i = 0; i < PlayerClanSkinCount[playerid]; i++)
    {
        if (PlayerClanSkins[playerid][i][PCS_SkinID] == skinid)
            return i;
    }
    return -1;
}

stock CanUseClanSkin(playerid, idx)
{
    switch (PlayerClanSkins[playerid][idx][PCS_Requisite])
    {
        case CLAN_SKIN_REQ_RANK:
        {
            new required = PlayerClanSkins[playerid][idx][PCS_RankLevel];
            return (required >= 0 && PlayerRank[playerid][Level] >= required);
        }
        case CLAN_SKIN_REQ_SUBDIVISION:
        {
            new subId = PlayerClanSkins[playerid][idx][PCS_RequisiteID];
            return (subId > 0 && PlayerSubdivision[playerid][ID] == subId);
        }
    }
    return 1;
}

stock ClanSkins_DefaultSkin(playerid)
{
    if (PlayerClan[playerid][ClanID] > 0 && PlayerClan[playerid][ClanSkin] > 0)
        return PlayerClan[playerid][ClanSkin];
    return CLAN_SKIN_FALLBACK;
}

stock ClanSkins_SetSkinSilently(playerid, skinid)
{
    Player[playerid][Skin] = skinid;

    if (RandomMode[playerid])
        return 1;

    new team, oldSkin, Float:spawnX, Float:spawnY, Float:spawnZ, Float:angle;
    new WEAPON:weapon1, ammo1, WEAPON:weapon2, ammo2, WEAPON:weapon3, ammo3;

    GetSpawnInfo(playerid, team, oldSkin,
                 spawnX, spawnY, spawnZ, angle,
                 weapon1, ammo1, weapon2, ammo2, weapon3, ammo3);
    SetSpawnInfo(playerid, team, skinid,
                 spawnX, spawnY, spawnZ, angle,
                 weapon1, ammo1, weapon2, ammo2, weapon3, ammo3);

    new PLAYER_STATE:pstate = GetPlayerState(playerid);
    if (pstate != PLAYER_STATE_NONE && pstate != PLAYER_STATE_WASTED && pstate != PLAYER_STATE_SPECTATING)
        SetPlayerSkin(playerid, skinid);
    return 1;
}

// Resets Player[Skin] when it is a custom clan skin the player can no longer wear.
stock ClanSkins_ValidatePlayerSkin(playerid)
{
    new skinid = Player[playerid][Skin];
    if (IsVanillaSkinID(skinid))
        return 1;

    new clanid = PlayerClan[playerid][ClanID];
    if (clanid > 0 && GetClanCustomSkinClan(skinid) == clanid)
    {
        new idx = ClanSkins_FindIndex(playerid, skinid);
        if (idx != -1 && CanUseClanSkin(playerid, idx))
            return 1;
    }

    ClanSkins_SetSkinSilently(playerid, ClanSkins_DefaultSkin(playerid));
    SendWZMessage(playerid, COLOR_CRIMSON, "Tu skin de clan ya no esta disponible, se restablecio la skin por defecto.");
    return 0;
}

// Called when the player joins a clan: the clan default applies once, later changes win.
stock ClanSkins_ApplyClanDefault(playerid)
{
    if (PlayerClan[playerid][ClanSkin] > 0)
        ClanSkins_SetSkinSilently(playerid, PlayerClan[playerid][ClanSkin]);
    return 1;
}

stock ClanSkins_RequisiteText(playerid, idx, dest[], len)
{
    switch (PlayerClanSkins[playerid][idx][PCS_Requisite])
    {
        case CLAN_SKIN_REQ_RANK:
        {
            if (PlayerClanSkins[playerid][idx][PCS_RankLevel] < 0)
                format(dest, len, "Rango (eliminado)");
            else
                format(dest, len, "Rango %s", PlayerClanSkins[playerid][idx][PCS_RankName]);
        }
        case CLAN_SKIN_REQ_SUBDIVISION:
        {
            if (PlayerClanSkins[playerid][idx][PCS_SubAcronym][0] == EOS)
                format(dest, len, "Rama (eliminada)");
            else
                format(dest, len, "Rama %s", PlayerClanSkins[playerid][idx][PCS_SubAcronym]);
        }
        default:
            format(dest, len, "Ninguno");
    }
    return 1;
}

CMD:cskin(playerid, params[])
{
    new clanid = PlayerClan[playerid][ClanID];
    if (clanid <= 0)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No perteneces a ningun clan.");

    if (RandomMode[playerid])
        return SendWZMessage(playerid, COLOR_CRIMSON, "No podes cambiar tu skin de clan en modo random.");

    new query[768];
    ClanSkins_FormatListQuery(query, sizeof query, clanid);

    yield 1;
    await mysql_aquery(Connection, query);
    if (!IsPlayerConnected(playerid) || PlayerClan[playerid][ClanID] != clanid)
        return 1;

    ClanSkins_ReadPlayerList(playerid, clanid);
    ClanSkins_ValidatePlayerSkin(playerid);

    new hasDefault = (PlayerClan[playerid][ClanSkin] > 0);
    new count = PlayerClanSkinCount[playerid];

    if (!hasDefault && count == 0)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Tu clan no tiene skins disponibles.");

    new list[2048], reqText[48], status[32];
    new listitem, inputtext[8];

    for (;;)
    {
        format(list, sizeof list, "Skin\tRequisito\tEstado\n");

        if (hasDefault)
        {
            if (Player[playerid][Skin] == PlayerClan[playerid][ClanSkin])
                format(status, sizeof status, "{FFD700}En uso");
            else
                format(status, sizeof status, "{00FF00}Disponible");
            format(list, sizeof list, "%sSkin por defecto del clan\tNinguno\t%s\n", list, status);
        }

        for (new i = 0; i < count; i++)
        {
            ClanSkins_RequisiteText(playerid, i, reqText, sizeof reqText);

            if (Player[playerid][Skin] == PlayerClanSkins[playerid][i][PCS_SkinID])
            {
                format(list, sizeof list, "%s%s\t%s\t{FFD700}En uso\n",
                       list, PlayerClanSkins[playerid][i][PCS_Nickname], reqText);
            }
            else if (CanUseClanSkin(playerid, i))
            {
                format(list, sizeof list, "%s%s\t%s\t{00FF00}Disponible\n",
                       list, PlayerClanSkins[playerid][i][PCS_Nickname], reqText);
            }
            else
            {
                format(list, sizeof list, "%s{AAAAAA}%s\t{AAAAAA}%s\t{FF5555}Bloqueada\n",
                       list, PlayerClanSkins[playerid][i][PCS_Nickname], reqText);
            }
        }

        if (!AwaitDialog(playerid, DIALOG_STYLE_TABLIST_HEADERS, "Skins del clan", list, "Usar", "Cerrar", listitem, inputtext))
            return 1;
        if (!IsPlayerConnected(playerid) || PlayerClan[playerid][ClanID] != clanid)
            return 1;

        if (hasDefault)
        {
            if (listitem == 0)
            {
                ApplySkinChange(playerid, PlayerClan[playerid][ClanSkin]);
                return 1;
            }
            listitem--;
        }

        if (listitem < 0 || listitem >= count)
            return 1;

        if (!CanUseClanSkin(playerid, listitem))
        {
            ClanSkins_RequisiteText(playerid, listitem, reqText, sizeof reqText);
            format(szString, sizeof szString, "No cumplis el requisito para esta skin (%s).", reqText);
            SendWZMessage(playerid, COLOR_CRIMSON, szString);
            continue;
        }

        ApplySkinChange(playerid, PlayerClanSkins[playerid][listitem][PCS_SkinID]);
        return 1;
    }
}

hook OnPlayerDisconnect(playerid, reason)
{
    PlayerClanSkinCount[playerid] = 0;
    PlayerClanSkinsClan[playerid] = 0;
    return 1;
}
