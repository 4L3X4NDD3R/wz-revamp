#include <pp-hooks>

#if !defined MAX_CALLING_CARDS
    #define MAX_CALLING_CARDS (512)
#endif

#define CC_PAGE_SIZE           (24)
#define CC_UNLOCK_BITS         ((MAX_CALLING_CARDS + 31) / 32)
#define CC_MAX_WEAPON_ID       (46)

#define CC_UNLOCK_DEFAULT      (0)
#define CC_UNLOCK_KILLS        (1)
#define CC_UNLOCK_CAPTURES     (2)
#define CC_UNLOCK_SCORE        (3)
#define CC_UNLOCK_WEAPON_KILLS (4)
#define CC_UNLOCK_VIP          (5)
#define CC_UNLOCK_PLAYTIME     (6)
#define CC_UNLOCK_KILLSTREAK   (7)
#define CC_UNLOCK_MONEY        (8)
#define CC_UNLOCK_DEATHS       (9)
#define CC_UNLOCK_HEALS        (10)
#define CC_UNLOCK_AMMO_GIVES   (11)
#define CC_UNLOCK_ADMIN        (12)

enum E_CALLING_CARD_DEF
{
    CCKey[32],
    CCName[48],
    CCRarity,
    CCUnlockType,
    CCUnlockAmount,
    CCUnlockParam,
    CCSortOrder
}

new CallingCardDefs[MAX_CALLING_CARDS][E_CALLING_CARD_DEF];
new CallingCardDefCount;
new bool:CallingCardDefsReady;

new CallingCardUnlockBits[MAX_PLAYERS][CC_UNLOCK_BITS];
new CallingCardMenuPage[MAX_PLAYERS];
new PlayerWeaponKills[MAX_PLAYERS][CC_MAX_WEAPON_ID + 1];
new bool:CallingCardAdminBrowse[MAX_PLAYERS];

forward CallingCards_LoadDefs();
forward CallingCards_TryUnlockAll(playerid);
forward CallingCards_EnsureDefaultUnlock(playerid);

stock CallingCards_ResetPlayer(playerid)
{
    for (new i; i < CC_UNLOCK_BITS; i++)
        CallingCardUnlockBits[playerid][i] = 0;
    CallingCardMenuPage[playerid] = 0;
    CallingCardAdminBrowse[playerid] = false;
    for (new w; w <= CC_MAX_WEAPON_ID; w++)
        PlayerWeaponKills[playerid][w] = 0;
}

stock bool:CallingCards_IsAdminBrowse(playerid)
{
    return CallingCardAdminBrowse[playerid];
}

stock CallingCards_SetAdminBrowse(playerid, bool:enabled)
{
    CallingCardAdminBrowse[playerid] = enabled;
}

stock CallingCards_SanitizePipe(const input[], output[], len)
{
    new j;
    for (new i; input[i] != '\0' && j < len - 1; i++)
    {
        output[j++] = (input[i] == '|') ? ('_') : (input[i]);
    }
    output[j] = '\0';
}

stock CallingCards_JsonEscape(const input[], output[], len)
{
    new j;
    for (new i; input[i] != '\0' && j < len - 1; i++)
    {
        if ((input[i] == '"' || input[i] == '\\') && j < len - 2)
        {
            output[j++] = '\\';
            output[j++] = input[i];
        }
        else if (input[i] != '\n' && input[i] != '\r')
        {
            output[j++] = input[i];
        }
    }
    output[j] = '\0';
}

stock CallingCards_SlugFromTag(const tag[], output[], len)
{
    new j;
    for (new i; tag[i] != '\0' && j < len - 1; i++)
    {
        new ch = tag[i];
        if ('A' <= ch <= 'Z')
            ch = ch + ('a' - 'A');
        if (('a' <= ch <= 'z') || ('0' <= ch <= '9'))
            output[j++] = ch;
    }
    output[j] = '\0';
}

stock CallingCards_FindIndex(const key[])
{
    for (new i; i < CallingCardDefCount; i++)
    {
        if (!strcmp(CallingCardDefs[i][CCKey], key, true))
            return i;
    }
    return -1;
}

stock CallingCards_GetDisplayName(const key[], output[], len)
{
    new idx = CallingCards_FindIndex(key);
    if (idx == -1)
    {
        format(output, len, "%s", key);
        return 0;
    }
    format(output, len, "%s", CallingCardDefs[idx][CCName]);
    return 1;
}

stock bool:CallingCards_IsUnlocked(playerid, index)
{
    if (index < 0 || index >= CallingCardDefCount)
        return false;
    new word = index / 32;
    new bit = index % 32;
    return (CallingCardUnlockBits[playerid][word] & (1 << bit)) != 0;
}

stock CallingCards_SetUnlocked(playerid, index, bool:value)
{
    if (index < 0 || index >= CallingCardDefCount)
        return 0;
    new word = index / 32;
    new bit = index % 32;
    if (value)
        CallingCardUnlockBits[playerid][word] |= (1 << bit);
    else
        CallingCardUnlockBits[playerid][word] &= ~(1 << bit);
    return 1;
}

stock CallingCards_CountUnlocked(playerid)
{
    new count;
    for (new i; i < CallingCardDefCount; i++)
    {
        if (CallingCards_IsUnlocked(playerid, i))
            count++;
    }
    return count;
}

stock CallingCards_GetWeaponKills(playerid, weaponid)
{
    if (weaponid < 0 || weaponid > CC_MAX_WEAPON_ID)
        return 0;
    return PlayerWeaponKills[playerid][weaponid];
}

stock CallingCards_NoteWeaponKill(playerid, weaponid)
{
    if (!IsPlayerConnected(playerid) || weaponid < 0 || weaponid > CC_MAX_WEAPON_ID)
        return 0;
    PlayerWeaponKills[playerid][weaponid]++;
    return PlayerWeaponKills[playerid][weaponid];
}

stock CallingCards_GetKillstreakProgress(playerid)
{
    new current = GetKillStreak(playerid);
    new best = Player[playerid][BestKillStreak];
    return (current > best) ? current : best;
}

stock CallingCards_FormatWeaponName(weaponid, output[], len)
{
    switch (weaponid)
    {
        case 25: format(output, len, "escopeta");
        case 29: format(output, len, "MP5");
        case 30: format(output, len, "AK-47");
        case 31: format(output, len, "M4");
        case 33: format(output, len, "rifle");
        case 34: format(output, len, "francotirador");
        default: format(output, len, "arma %d", weaponid);
    }
}

stock CallingCards_GetProgress(playerid, index)
{
    if (index < 0 || index >= CallingCardDefCount)
        return 0;

    switch (CallingCardDefs[index][CCUnlockType])
    {
        case CC_UNLOCK_DEFAULT:
            return 1;
        case CC_UNLOCK_KILLS:
            return Player[playerid][Kills];
        case CC_UNLOCK_CAPTURES:
            return Player[playerid][Captures];
        case CC_UNLOCK_SCORE:
            return GetPlayerScore(playerid);
        case CC_UNLOCK_VIP:
            return Player[playerid][VIPLevel];
        case CC_UNLOCK_WEAPON_KILLS:
            return CallingCards_GetWeaponKills(playerid, CallingCardDefs[index][CCUnlockParam]);
        case CC_UNLOCK_PLAYTIME:
            return GetPlayerPlaytime(playerid);
        case CC_UNLOCK_KILLSTREAK:
            return CallingCards_GetKillstreakProgress(playerid);
        case CC_UNLOCK_MONEY:
            return GetPlayerMoney(playerid);
        case CC_UNLOCK_DEATHS:
            return Player[playerid][Deaths];
        case CC_UNLOCK_HEALS:
            return Player[playerid][HealsGiven];
        case CC_UNLOCK_AMMO_GIVES:
            return Player[playerid][AmmoGiven];
        case CC_UNLOCK_ADMIN:
            return Player[playerid][AdminLevel];
    }
    return 0;
}

stock CallingCards_FormatRequirement(index, output[], len)
{
    if (index < 0 || index >= CallingCardDefCount)
    {
        output[0] = '\0';
        return 0;
    }

    new amount = CallingCardDefs[index][CCUnlockAmount];
    new param = CallingCardDefs[index][CCUnlockParam];
    new weaponName[24];

    switch (CallingCardDefs[index][CCUnlockType])
    {
        case CC_UNLOCK_DEFAULT:
            format(output, len, "Desbloqueado por defecto");
        case CC_UNLOCK_KILLS:
            format(output, len, "Mata a %d jugadores", amount);
        case CC_UNLOCK_CAPTURES:
            format(output, len, "Participa en %d capturas", amount);
        case CC_UNLOCK_SCORE:
            format(output, len, "Alcanza %d de Score", amount);
        case CC_UNLOCK_VIP:
            format(output, len, "Alcanza VIP nivel %d", amount);
        case CC_UNLOCK_WEAPON_KILLS:
        {
            CallingCards_FormatWeaponName(param, weaponName, sizeof weaponName);
            format(output, len, "Mata a %d jugadores con %s", amount, weaponName);
        }
        case CC_UNLOCK_PLAYTIME:
            format(output, len, "Juega %d horas", amount / 3600);
        case CC_UNLOCK_KILLSTREAK:
            format(output, len, "Consigue una killstreak de %d", amount);
        case CC_UNLOCK_MONEY:
            format(output, len, "Alcanza $%d", amount);
        case CC_UNLOCK_DEATHS:
            format(output, len, "Muere %d veces", amount);
        case CC_UNLOCK_HEALS:
            format(output, len, "Cura a un companero %d veces", amount);
        case CC_UNLOCK_AMMO_GIVES:
            format(output, len, "Da municion a un companero %d veces", amount);
        case CC_UNLOCK_ADMIN:
            format(output, len, "Alcanza admin nivel %d", amount);
        default:
            format(output, len, "Requisito desconocido");
    }
    return 1;
}

stock bool:CallingCards_MeetsRequirement(playerid, index)
{
    if (index < 0 || index >= CallingCardDefCount)
        return false;
    if (CallingCardDefs[index][CCUnlockType] == CC_UNLOCK_DEFAULT)
        return true;
    return CallingCards_GetProgress(playerid, index) >= CallingCardDefs[index][CCUnlockAmount];
}

stock CallingCards_Grant(playerid, index, bool:notify)
{
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged])
        return 0;
    if (index < 0 || index >= CallingCardDefCount)
        return 0;
    if (CallingCards_IsUnlocked(playerid, index))
        return 0;
    if (Player[playerid][ID] <= 0)
        return 0;

    CallingCards_SetUnlocked(playerid, index, true);

    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "INSERT IGNORE INTO user_banner_unlocks (user_id, banner_key) VALUES (%d, '%e')",
                 Player[playerid][ID], CallingCardDefs[index][CCKey]);
    mysql_tquery(Connection, szQuery);

    if (notify)
    {
        format(szString, sizeof(szString),
               "{00FF00}[WZ] Banner desbloqueado: %s", CallingCardDefs[index][CCName]);
        SendClientMessage(playerid, -1, szString);
    }
    return 1;
}

stock CallingCards_ClampEquipped(playerid)
{
    new idx = CallingCards_FindIndex(Player[playerid][EquippedBanner]);
    if (idx == -1 || !CallingCards_IsUnlocked(playerid, idx))
    {
        format(Player[playerid][EquippedBanner], 32, "warzone");
        idx = CallingCards_FindIndex("warzone");
        if (idx != -1)
            CallingCards_Grant(playerid, idx, false);
    }
}

public CallingCards_EnsureDefaultUnlock(playerid)
{
    for (new i; i < CallingCardDefCount; i++)
    {
        if (CallingCardDefs[i][CCUnlockType] == CC_UNLOCK_DEFAULT)
            CallingCards_Grant(playerid, i, false);
    }
    CallingCards_ClampEquipped(playerid);
    return 1;
}

public CallingCards_TryUnlockAll(playerid)
{
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged])
        return 0;
    if (!CallingCardDefsReady)
        return 0;

    CallingCards_EnsureDefaultUnlock(playerid);

    for (new i; i < CallingCardDefCount; i++)
    {
        if (CallingCards_IsUnlocked(playerid, i))
            continue;
        if (CallingCards_MeetsRequirement(playerid, i))
            CallingCards_Grant(playerid, i, true);
    }
    CallingCards_ClampEquipped(playerid);
    return 1;
}

stock CallingCards_OnMoneyChanged(playerid)
{
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged])
        return 0;
    Player[playerid][Money] = GetPlayerMoney(playerid);
    CallingCards_TryUnlockAll(playerid);
    return 1;
}

stock CallingCards_Equip(playerid, const key[])
{
    new idx = CallingCards_FindIndex(key);
    if (idx == -1)
        return 0;
    if (!CallingCards_IsUnlocked(playerid, idx))
        return -1;

    format(Player[playerid][EquippedBanner], 32, "%s", CallingCardDefs[idx][CCKey]);

    if (Player[playerid][ID] > 0)
    {
        mysql_format(Connection, szQuery, sizeof(szQuery),
                     "UPDATE users SET equipped_banner = '%e' WHERE id = %d",
                     Player[playerid][EquippedBanner], Player[playerid][ID]);
        mysql_tquery(Connection, szQuery);
    }
    return 1;
}

stock CallingCards_AdminEquip(playerid, const key[])
{
    new idx = CallingCards_FindIndex(key);
    if (idx == -1)
        return 0;

    CallingCards_Grant(playerid, idx, false);
    return CallingCards_Equip(playerid, key);
}

stock CallingCards_GetEquippedKey(playerid, output[], len)
{
    format(output, len, "%s", Player[playerid][EquippedBanner]);
    new idx = CallingCards_FindIndex(output);
    if (idx == -1 || !CallingCards_IsUnlocked(playerid, idx))
        format(output, len, "warzone");
}

stock CallingCards_BuildMenuPage(playerid, page, output[], len)
{
    if (!CallingCardDefsReady || CallingCardDefCount <= 0)
    {
        format(output, len, "{\"equipped\":\"warzone\",\"equippedName\":\"Warzone\",\"collected\":[0,0],\"page\":0,\"pageSize\":%d,\"total\":0,\"clanTag\":\"\",\"clanSlug\":\"\",\"clanColor\":\"444444\",\"score\":0,\"cards\":[]}", CC_PAGE_SIZE);
        return 0;
    }

    new bool:adminBrowse = CallingCards_IsAdminBrowse(playerid);

    // Admin browse: surface ADMIN-gated cards first so they are easy to find.
    static order[MAX_CALLING_CARDS];
    new orderCount;
    if (adminBrowse)
    {
        for (new i; i < CallingCardDefCount; i++)
        {
            if (CallingCardDefs[i][CCUnlockType] == CC_UNLOCK_ADMIN)
                order[orderCount++] = i;
        }
        for (new i; i < CallingCardDefCount; i++)
        {
            if (CallingCardDefs[i][CCUnlockType] != CC_UNLOCK_ADMIN)
                order[orderCount++] = i;
        }
    }
    else
    {
        for (new i; i < CallingCardDefCount; i++)
            order[orderCount++] = i;
    }

    new maxPage = (orderCount - 1) / CC_PAGE_SIZE;
    if (page < 0) page = 0;
    if (page > maxPage) page = maxPage;
    CallingCardMenuPage[playerid] = page;

    new start = page * CC_PAGE_SIZE;
    new end = start + CC_PAGE_SIZE;
    if (end > orderCount)
        end = orderCount;

    new clanTag[16], clanSlug[16], clanColor[12];
    clanTag[0] = '\0';
    clanSlug[0] = '\0';
    format(clanColor, sizeof clanColor, "444444");

    if (PlayerClan[playerid][ClanID] > 0)
    {
        CallingCards_SanitizePipe(PlayerClan[playerid][ClanTag], clanTag, sizeof clanTag);
        CallingCards_SlugFromTag(PlayerClan[playerid][ClanTag], clanSlug, sizeof clanSlug);
        format(clanColor, sizeof clanColor, "%06x", PlayerClan[playerid][ClanColor] >>> 8);
    }

    new equipped[32];
    CallingCards_GetEquippedKey(playerid, equipped, sizeof equipped);
    new equippedIdx = CallingCards_FindIndex(equipped);
    new equippedNameEsc[64];
    if (equippedIdx != -1)
        CallingCards_JsonEscape(CallingCardDefs[equippedIdx][CCName], equippedNameEsc, sizeof equippedNameEsc);
    else
        format(equippedNameEsc, sizeof equippedNameEsc, "Warzone");

    new unlockedCount = adminBrowse ? orderCount : CallingCards_CountUnlocked(playerid);
    new score = GetPlayerScore(playerid);

    format(output, len,
           "{\"equipped\":\"%s\",\"equippedName\":\"%s\",\"collected\":[%d,%d],\"page\":%d,\"pageSize\":%d,\"total\":%d,\"clanTag\":\"%s\",\"clanSlug\":\"%s\",\"clanColor\":\"%s\",\"score\":%d,\"cards\":[",
           equipped, equippedNameEsc, unlockedCount, orderCount, page, CC_PAGE_SIZE, orderCount,
           clanTag, clanSlug, clanColor, score);

    new cardJson[384];
    new nameEsc[64];
    new req[96];
    new reqEsc[128];
    new bool:first = true;

    for (new slot = start; slot < end; slot++)
    {
        new i = order[slot];
        CallingCards_JsonEscape(CallingCardDefs[i][CCName], nameEsc, sizeof nameEsc);
        CallingCards_FormatRequirement(i, req, sizeof req);
        CallingCards_JsonEscape(req, reqEsc, sizeof reqEsc);

        new bool:unlocked = adminBrowse || CallingCards_IsUnlocked(playerid, i);
        new progress = CallingCards_GetProgress(playerid, i);
        new needed = CallingCardDefs[i][CCUnlockAmount];
        if (CallingCardDefs[i][CCUnlockType] == CC_UNLOCK_DEFAULT)
            needed = 0;
        // UI shows playtime in hours (storage/checks stay in seconds).
        if (CallingCardDefs[i][CCUnlockType] == CC_UNLOCK_PLAYTIME)
        {
            progress = progress / 3600;
            needed = needed / 3600;
        }
        if (adminBrowse && needed > 0)
            progress = needed;

        format(cardJson, sizeof cardJson,
               "%s{\"key\":\"%s\",\"name\":\"%s\",\"rarity\":%d,\"unlocked\":%s,\"progress\":%d,\"needed\":%d,\"req\":\"%s\"}",
               first ? ("") : (","),
               CallingCardDefs[i][CCKey],
               nameEsc,
               CallingCardDefs[i][CCRarity],
               unlocked ? ("true") : ("false"),
               progress,
               needed,
               reqEsc);

        if (strlen(output) + strlen(cardJson) + 2 >= len)
            break;

        strcat(output, cardJson, len);
        first = false;
    }

    strcat(output, "]}", len);
    return 1;
}

public CallingCards_LoadDefs()
{
    yield 1;
    await mysql_aquery(Connection,
                 "SELECT `key`, `name`, `rarity`, `unlock_type`, `unlock_amount`, `unlock_param`, `sort_order` \
                  FROM calling_card_defs ORDER BY sort_order ASC, `key` ASC");

    CallingCardDefCount = 0;
    CallingCardDefsReady = false;

    new rows = cache_num_rows();
    if (rows > MAX_CALLING_CARDS)
        rows = MAX_CALLING_CARDS;

    for (new i; i < rows; i++)
    {
        cache_get_value_name(i, "key", CallingCardDefs[i][CCKey]);
        cache_get_value_name(i, "name", CallingCardDefs[i][CCName]);
        cache_get_value_name_int(i, "rarity", CallingCardDefs[i][CCRarity]);
        cache_get_value_name_int(i, "unlock_type", CallingCardDefs[i][CCUnlockType]);
        cache_get_value_name_int(i, "unlock_amount", CallingCardDefs[i][CCUnlockAmount]);
        cache_get_value_name_int(i, "unlock_param", CallingCardDefs[i][CCUnlockParam]);
        cache_get_value_name_int(i, "sort_order", CallingCardDefs[i][CCSortOrder]);
        CallingCardDefCount++;
    }

    CallingCardDefsReady = CallingCardDefCount > 0;
    printf("[calling-cards] loaded %d defs", CallingCardDefCount);
    return 1;
}

stock CallingCards_LoadPlayer(playerid)
{
    CallingCards_ResetPlayer(playerid);

    if (!Player[playerid][Logged] || Player[playerid][ID] <= 0)
        return 0;

    yield 1;
    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "SELECT banner_key FROM user_banner_unlocks WHERE user_id = %d",
                 Player[playerid][ID]);
    await mysql_aquery(Connection, szQuery);
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged])
        return 1;

    new rows = cache_num_rows();
    for (new i; i < rows; i++)
    {
        new key[32];
        cache_get_value_name(i, "banner_key", key);
        new idx = CallingCards_FindIndex(key);
        if (idx != -1)
            CallingCards_SetUnlocked(playerid, idx, true);
    }

    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "SELECT weapon, COUNT(*) AS cnt FROM kills WHERE killer_id = %d GROUP BY weapon",
                 Player[playerid][ID]);
    await mysql_aquery(Connection, szQuery);
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged])
        return 1;

    for (new w; w <= CC_MAX_WEAPON_ID; w++)
        PlayerWeaponKills[playerid][w] = 0;

    rows = cache_num_rows();
    for (new i; i < rows; i++)
    {
        new weaponid, cnt;
        cache_get_value_name_int(i, "weapon", weaponid);
        cache_get_value_name_int(i, "cnt", cnt);
        if (weaponid >= 0 && weaponid <= CC_MAX_WEAPON_ID)
            PlayerWeaponKills[playerid][weaponid] = cnt;
    }

    CallingCards_TryUnlockAll(playerid);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    CallingCards_ResetPlayer(playerid);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    CallingCards_ResetPlayer(playerid);
    return 1;
}
