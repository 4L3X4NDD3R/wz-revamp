#include <pp-hooks>

// ODI terminal. Pawn is the only gatekeeper: it filters by clan access and only emits
// what the player may read. Sealed fragments never carry title or body, is_fake never leaves MySQL.

forward Odi_ShowDeferred(playerid);
forward Odi_OnList(playerid, accountid);
forward Odi_OnDoc(playerid, accountid, docid);
forward Odi_OnFragments(playerid, accountid, docid, full);
forward OnCefOdiReady(playerid, browserid);
forward OnCefOdiClose(playerid, browserid);
forward OnCefOdiRequest(playerid, browserid, const docStr[]);

new bool:OdiOpen[MAX_PLAYERS];
new bool:OdiShown[MAX_PLAYERS];
new OdiShowTimer[MAX_PLAYERS];
new OdiLastRequest[MAX_PLAYERS];

hook OnGameModeInit()
{
    CEF_RegisterEvent("odi:ready", "OnCefOdiReady");
    CEF_RegisterEvent("odi:close", "OnCefOdiClose");
    CEF_RegisterEvent("odi:request", "OnCefOdiRequest", Argument_String);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    OdiOpen[playerid] = false;
    OdiShown[playerid] = false;
    OdiShowTimer[playerid] = -1;
    OdiLastRequest[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    Odi_CancelShowTimer(playerid);
    OdiOpen[playerid] = false;
    OdiShown[playerid] = false;
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    #pragma unused killerid, reason
    if (OdiOpen[playerid])
        Odi_Hide(playerid);
    return 1;
}

stock bool:Odi_IsOpen(playerid)
{
    return OdiOpen[playerid];
}

stock Odi_CancelShowTimer(playerid)
{
    if (OdiShowTimer[playerid] != -1)
    {
        KillTimer(OdiShowTimer[playerid]);
        OdiShowTimer[playerid] = -1;
    }
    return 1;
}

stock Odi_Open(playerid)
{
    if (!Season_IsLogged(playerid))
        return 0;

    if (gPreseasonActive)
        return 0;

    if (Cine_IsWatching(playerid))
    {
        Odi_Msg(playerid, "Espera a que termine la cinematica.");
        return 0;
    }

    if (!Cef_IsPlayerReady(playerid))
    {
        Odi_Msg(playerid, "La terminal requiere CEF. Entra con el Warzone Launcher.");
        return 0;
    }

    if (OdiOpen[playerid])
    {
        Odi_SendList(playerid);
        return 1;
    }

    Season_CloseOtherPanels(playerid);

    OdiOpen[playerid] = true;
    OdiShown[playerid] = false;
    TogglePlayerControllable(playerid, false);
    CEF_ToggleChatInput(playerid, false);
    Cef_EnsureBrowser(playerid);
    PlayerPlaySound(playerid, 1039, 0.0, 0.0, 0.0);

    // Mount the view while CEF is still hidden, then show on ready or after the fallback delay.
    if (Cef_IsBrowserLive(playerid))
        Odi_EmitSession(playerid);
    Odi_SendList(playerid);

    Odi_CancelShowTimer(playerid);
    OdiShowTimer[playerid] = SetTimerEx("Odi_ShowDeferred", ODI_SHOW_DELAY_MS, false, "i", playerid);
    return 1;
}

stock Odi_EmitSession(playerid)
{
    new name[MAX_PLAYER_NAME], tag[16], idStr[12], seasonLabel[72], chapterLabel[96], active[2];
    Season_AccountName(playerid, name, sizeof name);
    Season_ClanTag(playerid, tag, sizeof tag);
    format(idStr, sizeof idStr, "%d", Season_AccountId(playerid));

    if (gSeasonActive)
    {
        strcopy(seasonLabel, gSeasonName, sizeof seasonLabel);
        if (gChapterId != 0)
            format(chapterLabel, sizeof chapterLabel, "CAP %d/%d - %s", gChapterOrder, gChapterTotal, gChapterTitle);
        else
            strcopy(chapterLabel, "SIN CAPITULO ACTIVO", sizeof chapterLabel);
        strcopy(active, "1", sizeof active);
    }
    else
    {
        strcopy(seasonLabel, "SIN TEMPORADA ACTIVA", sizeof seasonLabel);
        strcopy(chapterLabel, "ARCHIVO PUBLICO", sizeof chapterLabel);
        strcopy(active, "0", sizeof active);
    }

    CEF_EmitEvent(playerid, BROWSER_UI, "odi:open",
        CEF_STR(name), CEF_STR(tag), CEF_STR(idStr),
        CEF_STR(seasonLabel), CEF_STR(chapterLabel), CEF_STR(active));
    Event_EmitOdiCurrent(playerid);
    return 1;
}

stock Odi_ShowNow(playerid)
{
    if (!OdiOpen[playerid] || OdiShown[playerid])
        return 0;

    Odi_CancelShowTimer(playerid);
    OdiShown[playerid] = true;
    Cef_ShowBrowser(playerid, false);
    CEF_ToggleHudComponent(playerid, HUD_COMPONENT_ALL, false);
    return 1;
}

stock Odi_Hide(playerid)
{
    if (!OdiOpen[playerid])
        return 0;

    Odi_CancelShowTimer(playerid);
    OdiOpen[playerid] = false;
    OdiShown[playerid] = false;

    if (Cef_IsBrowserLive(playerid))
        CEF_EmitEvent(playerid, BROWSER_UI, "odi:close");

    Cef_HideBrowser(playerid, true);
    TogglePlayerControllable(playerid, true);
    return 1;
}

public Odi_ShowDeferred(playerid)
{
    OdiShowTimer[playerid] = -1;
    if (!IsPlayerConnected(playerid))
        return 0;
    Odi_ShowNow(playerid);
    return 1;
}

public OnCefOdiReady(playerid, browserid)
{
    #pragma unused browserid
    if (OdiOpen[playerid])
        Odi_ShowNow(playerid);
    return 1;
}

public OnCefOdiClose(playerid, browserid)
{
    #pragma unused browserid
    Odi_Hide(playerid);
    return 1;
}

public OnCefOdiRequest(playerid, browserid, const docStr[])
{
    #pragma unused browserid
    new docid = strval(docStr);
    if (docid > 0)
        Odi_RequestDoc(playerid, docid);
    return 1;
}

// Lore is public once its season left draft. Intel: full if public or clan holds fragment 0,
// partial if the clan holds some fragments, locked (code only) while its season is active.
stock Odi_SendList(playerid)
{
    new clanid = Season_ClanId(playerid);
    new accountid = Season_AccountId(playerid);
    new activeSeason = 0;
    if (gSeasonActive)
        activeSeason = gSeasonId;

    new query[1700];
    mysql_format(Connection, query, sizeof query,
        "SELECT d.`id`, d.`season_id`, d.`category`, d.`code`, d.`title`, d.`classification`, d.`reliability`, \
         IFNULL(DATE_FORMAT(d.`public_at`, '%%d/%%m'), '') AS `public_label`, \
         (d.`public_at` IS NOT NULL AND d.`public_at` <= NOW()) AS `is_public`, \
         s.`name` AS `season_name`, \
         (SELECT COUNT(*) FROM `odi_access` a WHERE a.`document_id` = d.`id` AND a.`clan_id` = %d AND a.`fragment_order` = 0) AS `full_access`, \
         (SELECT COUNT(*) FROM `odi_access` a WHERE a.`document_id` = d.`id` AND a.`clan_id` = %d AND a.`fragment_order` > 0) AS `frag_access`, \
         (SELECT COUNT(*) FROM `odi_views` v WHERE v.`document_id` = d.`id` AND v.`user_id` = %d) AS `seen` \
         FROM `odi_documents` d JOIN `seasons` s ON s.`id` = d.`season_id` \
         WHERE s.`status` <> 'draft' AND (d.`category` = 'lore' OR d.`season_id` = %d \
            OR (d.`public_at` IS NOT NULL AND d.`public_at` <= NOW())) \
         ORDER BY (d.`season_id` = %d) DESC, s.`id` DESC, (d.`category` = 'lore') DESC, d.`sort_order` ASC, d.`id` ASC \
         LIMIT %d",
        clanid, clanid, accountid, activeSeason, activeSeason, ODI_MAX_LIST);
    mysql_tquery(Connection, query, "Odi_OnList", "ii", playerid, accountid);
    return 1;
}

public Odi_OnList(playerid, accountid)
{
    if (!IsPlayerConnected(playerid) || !OdiOpen[playerid] || Season_AccountId(playerid) != accountid)
        return 1;
    if (!Cef_IsBrowserLive(playerid))
        return 1;

    new rows = cache_num_rows(), sent = 0;
    CEF_EmitEvent(playerid, BROWSER_UI, "odi:listbegin");

    for (new r = 0; r < rows; r++)
    {
        new docid, seasonid, reliability, isPublic, fullAccess, fragAccess, seen;
        new category[16], code[32], title[96], classification[24], publicLabel[8], seasonName[64];

        cache_get_value_name_int(r, "id", docid);
        cache_get_value_name_int(r, "season_id", seasonid);
        cache_get_value_name(r, "category", category, sizeof category);
        cache_get_value_name(r, "code", code, sizeof code);
        cache_get_value_name(r, "title", title, sizeof title);
        cache_get_value_name(r, "classification", classification, sizeof classification);
        cache_get_value_name_int(r, "reliability", reliability);
        cache_get_value_name(r, "public_label", publicLabel, sizeof publicLabel);
        cache_get_value_name_int(r, "is_public", isPublic);
        cache_get_value_name(r, "season_name", seasonName, sizeof seasonName);
        cache_get_value_name_int(r, "full_access", fullAccess);
        cache_get_value_name_int(r, "frag_access", fragAccess);
        cache_get_value_name_int(r, "seen", seen);

        new bool:isLore = (strcmp(category, "lore") == 0);
        new bool:isCurrent = (gSeasonActive && seasonid == gSeasonId);
        new access[8], group[8], exclusive[24];

        if (isLore || isPublic || fullAccess > 0)
            strcopy(access, "full", sizeof access);
        else if (fragAccess > 0)
            strcopy(access, "partial", sizeof access);
        else if (isCurrent)
        {
            strcopy(access, "locked", sizeof access);
            title[0] = EOS;
        }
        else
            continue;

        if (!isCurrent)
            strcopy(group, "archive", sizeof group);
        else if (isLore)
            strcopy(group, "lore", sizeof group);
        else if (strcmp(category, "transmission") == 0)
            strcopy(group, "signal", sizeof group);
        else
            strcopy(group, "intel", sizeof group);

        exclusive[0] = EOS;
        if (!isLore && !isPublic && (fullAccess > 0 || fragAccess > 0))
        {
            if (publicLabel[0] != EOS)
                format(exclusive, sizeof exclusive, "EXCLUSIVO HASTA %s", publicLabel);
            else
                strcopy(exclusive, "EXCLUSIVO", sizeof exclusive);
        }

        new docStr[12], relStr[8], seenStr[2];
        format(docStr, sizeof docStr, "%d", docid);
        format(relStr, sizeof relStr, "%d", reliability);
        format(seenStr, sizeof seenStr, "%d", (seen > 0) ? 1 : 0);

        CEF_EmitEvent(playerid, BROWSER_UI, "odi:item",
            CEF_STR(docStr), CEF_STR(group), CEF_STR(code), CEF_STR(title),
            CEF_STR(classification), CEF_STR(relStr), CEF_STR(access), CEF_STR(seenStr),
            CEF_STR(seasonName), CEF_STR(exclusive));
        sent++;
    }

    new countStr[8];
    format(countStr, sizeof countStr, "%d", sent);
    CEF_EmitEvent(playerid, BROWSER_UI, "odi:listend", CEF_STR(countStr));
    return 1;
}

stock Odi_RequestDoc(playerid, docid)
{
    if (!OdiOpen[playerid])
        return 0;

    new now = GetTickCount();
    if (now - OdiLastRequest[playerid] < ODI_REQUEST_COOLDOWN_MS)
        return 0;
    OdiLastRequest[playerid] = now;

    new clanid = Season_ClanId(playerid);
    new accountid = Season_AccountId(playerid);
    new query[1200];
    mysql_format(Connection, query, sizeof query,
        "SELECT d.`id`, d.`category`, d.`code`, d.`title`, d.`classification`, d.`reliability`, \
         IFNULL(d.`body`, '') AS `body`, \
         (d.`public_at` IS NOT NULL AND d.`public_at` <= NOW()) AS `is_public`, \
         (s.`status` <> 'draft') AS `released`, \
         (SELECT COUNT(*) FROM `odi_access` a WHERE a.`document_id` = d.`id` AND a.`clan_id` = %d AND a.`fragment_order` = 0) AS `full_access`, \
         (SELECT COUNT(*) FROM `odi_access` a WHERE a.`document_id` = d.`id` AND a.`clan_id` = %d AND a.`fragment_order` > 0) AS `frag_access`, \
         (SELECT COUNT(*) FROM `odi_fragments` f WHERE f.`document_id` = d.`id`) AS `frag_total` \
         FROM `odi_documents` d JOIN `seasons` s ON s.`id` = d.`season_id` WHERE d.`id` = %d LIMIT 1",
        clanid, clanid, docid);
    mysql_tquery(Connection, query, "Odi_OnDoc", "iii", playerid, accountid, docid);
    return 1;
}

public Odi_OnDoc(playerid, accountid, docid)
{
    if (!IsPlayerConnected(playerid) || !OdiOpen[playerid] || Season_AccountId(playerid) != accountid)
        return 1;
    if (!Cef_IsBrowserLive(playerid))
        return 1;

    new docStr[12];
    format(docStr, sizeof docStr, "%d", docid);

    if (!cache_num_rows())
    {
        CEF_EmitEvent(playerid, BROWSER_UI, "odi:denied", CEF_STR(docStr));
        return 1;
    }

    new reliability, isPublic, released, fullAccess, fragAccess, fragTotal;
    new category[16], code[32], title[96], classification[24];
    static body[ODI_MAX_TEXT];

    cache_get_value_name(0, "category", category, sizeof category);
    cache_get_value_name(0, "code", code, sizeof code);
    cache_get_value_name(0, "title", title, sizeof title);
    cache_get_value_name(0, "classification", classification, sizeof classification);
    cache_get_value_name_int(0, "reliability", reliability);
    cache_get_value_name(0, "body", body, sizeof body);
    cache_get_value_name_int(0, "is_public", isPublic);
    cache_get_value_name_int(0, "released", released);
    cache_get_value_name_int(0, "full_access", fullAccess);
    cache_get_value_name_int(0, "frag_access", fragAccess);
    cache_get_value_name_int(0, "frag_total", fragTotal);

    new bool:isLore = (strcmp(category, "lore") == 0);
    new bool:full = released && (isLore || isPublic || fullAccess > 0);
    new bool:partial = released && !full && fragAccess > 0 && fragTotal > 0;

    if (!full && !partial)
    {
        CEF_EmitEvent(playerid, BROWSER_UI, "odi:denied", CEF_STR(docStr));
        return 1;
    }

    new relStr[8], totalStr[8], access[8];
    format(relStr, sizeof relStr, "%d", reliability);
    format(totalStr, sizeof totalStr, "%d", fragTotal);
    if (full)
        strcopy(access, "full", sizeof access);
    else
        strcopy(access, "partial", sizeof access);

    CEF_EmitEvent(playerid, BROWSER_UI, "odi:doc",
        CEF_STR(docStr), CEF_STR(code), CEF_STR(title), CEF_STR(classification),
        CEF_STR(relStr), CEF_STR(access), CEF_STR(totalStr));

    if (full)
        Odi_EmitText(playerid, docStr, 0, body);

    new clanid = Season_ClanId(playerid);
    new ip[46], query[640];
    GetPlayerIp(playerid, ip, sizeof ip);
    mysql_format(Connection, query, sizeof query,
        "INSERT INTO `odi_views` (`user_id`, `clan_id`, `document_id`, `ip`) VALUES (%d, %d, %d, '%e')",
        accountid, clanid, docid, ip);
    mysql_tquery(Connection, query, "", "");

    if (fragTotal == 0)
    {
        CEF_EmitEvent(playerid, BROWSER_UI, "odi:docend", CEF_STR(docStr));
        return 1;
    }

    mysql_format(Connection, query, sizeof query,
        "SELECT f.`sort_order`, IFNULL(f.`title`, '') AS `title`, IFNULL(f.`body`, '') AS `body`, \
         IFNULL(f.`image`, '') AS `image`, \
         (SELECT COUNT(*) FROM `odi_access` a WHERE a.`document_id` = f.`document_id` AND a.`clan_id` = %d \
            AND a.`fragment_order` = f.`sort_order`) AS `has` \
         FROM `odi_fragments` f WHERE f.`document_id` = %d ORDER BY f.`sort_order` ASC",
        clanid, docid);
    mysql_tquery(Connection, query, "Odi_OnFragments", "iiii", playerid, accountid, docid, _:full);
    return 1;
}

public Odi_OnFragments(playerid, accountid, docid, full)
{
    if (!IsPlayerConnected(playerid) || !OdiOpen[playerid] || Season_AccountId(playerid) != accountid)
        return 1;
    if (!Cef_IsBrowserLive(playerid))
        return 1;

    new docStr[12], totalStr[8];
    new rows = cache_num_rows();
    format(docStr, sizeof docStr, "%d", docid);
    format(totalStr, sizeof totalStr, "%d", rows);

    static text[ODI_MAX_TEXT];
    for (new r = 0; r < rows; r++)
    {
        new order, has, title[96], image[128], orderStr[8];
        cache_get_value_name_int(r, "sort_order", order);
        cache_get_value_name_int(r, "has", has);
        format(orderStr, sizeof orderStr, "%d", order);

        if (!full && has == 0)
        {
            CEF_EmitEvent(playerid, BROWSER_UI, "odi:frag",
                CEF_STR(docStr), CEF_STR(orderStr), CEF_STR(totalStr), CEF_STR("0"), CEF_STR(""), CEF_STR(""));
            continue;
        }

        cache_get_value_name(r, "title", title, sizeof title);
        cache_get_value_name(r, "image", image, sizeof image);
        cache_get_value_name(r, "body", text, sizeof text);

        new url[192];
        url[0] = EOS;
        if (image[0] != EOS)
            Odi_CreateImageUrl(playerid, image, url, sizeof url);

        CEF_EmitEvent(playerid, BROWSER_UI, "odi:frag",
            CEF_STR(docStr), CEF_STR(orderStr), CEF_STR(totalStr), CEF_STR("1"), CEF_STR(title), CEF_STR(url));
        Odi_EmitText(playerid, docStr, order, text);
    }

    CEF_EmitEvent(playerid, BROWSER_UI, "odi:docend", CEF_STR(docStr));
    return 1;
}

// Splits long texts into chunks without breaking UTF-8 sequences.
stock Odi_EmitText(playerid, const docStr[], order, const text[])
{
    new len = strlen(text);
    if (len == 0)
        return 0;

    new orderStr[8], chunk[ODI_CHUNK_SIZE + 1];
    format(orderStr, sizeof orderStr, "%d", order);

    new pos = 0;
    while (pos < len)
    {
        new end = pos + ODI_CHUNK_SIZE;
        if (end > len)
            end = len;
        while (end < len && end > pos + 1 && (text[end] & 0xC0) == 0x80)
            end--;

        strmid(chunk, text, pos, end, sizeof chunk);
        CEF_EmitEvent(playerid, BROWSER_UI, "odi:chunk", CEF_STR(docStr), CEF_STR(orderStr), CEF_STR(chunk));
        pos = end;
    }
    return 1;
}

// One-use token, consumed by the web-app route /api/odi/img/[token].
stock Odi_CreateImageUrl(playerid, const image[], dest[], len)
{
    static const hex[] = "0123456789abcdef";
    new token[33];
    for (new i = 0; i < 32; i++)
        token[i] = hex[random(16)];
    token[32] = EOS;

    new query[320];
    mysql_format(Connection, query, sizeof query,
        "INSERT INTO `odi_image_grants` (`token`, `user_id`, `image`, `expires_at`) \
         VALUES ('%s', %d, '%e', NOW() + INTERVAL %d SECOND)",
        token, Season_AccountId(playerid), image, ODI_IMAGE_TOKEN_TTL_SECS);
    mysql_tquery(Connection, query, "", "");

    format(dest, len, "%s/api/odi/img/%s", ODI_IMAGE_BASE_URL, token);
    return 1;
}

stock Odi_NotifyUnlock(clanid, docid, fragorder, const code[])
{
    new line[144], docStr[12], fragStr[8];
    format(docStr, sizeof docStr, "%d", docid);
    format(fragStr, sizeof fragStr, "%d", fragorder);

    if (fragorder == 0)
        format(line, sizeof line, "Tu clan obtuvo acceso completo a %s.", code);
    else
        format(line, sizeof line, "Tu clan descifro el fragmento %d de %s.", fragorder, code);

    foreach (new i : Player)
    {
        if (!Season_IsLogged(i) || Season_ClanId(i) != clanid)
            continue;

        Odi_Msg(i, line);
        if (OdiOpen[i] && Cef_IsBrowserLive(i))
        {
            CEF_EmitEvent(i, BROWSER_UI, "odi:unlock", CEF_STR(docStr), CEF_STR(fragStr), CEF_STR(code));
            Odi_SendList(i);
        }
    }
    return 1;
}
