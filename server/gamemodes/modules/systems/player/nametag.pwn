// 0 = native nametag via SetPlayerName. 1 = legacy 3D text labels.
#define NAMETAG_LEGACY 0

#if NAMETAG_LEGACY

#include <pp-hooks>

#include <streamer>
#define NT_DISTANCE 20.0

// The original labels called this, but it was never defined. Keep the backup compilable.
stock GetPlayerDisplayName(playerid, dest[], len)
{
    if (PlayerClan[playerid][ClanNickname][0] != '\0')
        return strcopy(dest, PlayerClan[playerid][ClanNickname], len);

    return GetAccountName(playerid, dest, len);
}

new Text3D:NameTag[MAX_PLAYERS][MAX_PLAYERS];

hook OnGameModeInit()
{
    return 1;
}

hook OnPlayerConnect(playerid)
{
    for (new v = 0; v < MAX_PLAYERS; v++)
    {
        NameTag[playerid][v] = Text3D:INVALID_3DTEXT_ID;
        NameTag[v][playerid] = Text3D:INVALID_3DTEXT_ID;
    }
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    for (new v = 0; v < MAX_PLAYERS; v++)
    {
        if (IsValidDynamic3DTextLabel(NameTag[playerid][v]))
            DestroyDynamic3DTextLabel(NameTag[playerid][v]);

        if (IsValidDynamic3DTextLabel(NameTag[v][playerid]))
            DestroyDynamic3DTextLabel(NameTag[v][playerid]);
    }
    return 1;
}

stock UpdateOneNametag(viewer, target)
{
    if (!IsPlayerConnected(viewer) || !IsPlayerConnected(target))
        return 0;

    if (viewer == target)
        return 0;

    new pname[MAX_PLAYER_NAME];
    GetPlayerDisplayName(target, pname, sizeof(pname));

    new labeltext[64];
    format(labeltext, sizeof(labeltext), "%s %s {FFFFFF}(%d)", PlayerRank[target][Acronym], pname, target);


    new finalColor;

    new bool:sameClan =
        PlayerClan[viewer][ClanID] != 0 &&
        PlayerClan[viewer][ClanID] == PlayerClan[target][ClanID];

    if (PlayerClan[target][ClanID] == 0)
    {
        finalColor = SOLID(COLOR_NOCLAN);
    }
    else if (sameClan)
    {
        new col = GetCompanyColor(Player[target][Comp]);
        finalColor = (col != -1 ? SOLID(col) : SOLID(PlayerClan[target][ClanColor]));
    }
    else
    {
        finalColor = SOLID(PlayerClan[target][ClanColor]);
    }

    if (!IsValidDynamic3DTextLabel(NameTag[viewer][target]))
    {
        NameTag[viewer][target] = CreateDynamic3DTextLabel(
                                      labeltext,
                                      finalColor,
                                      0.0, 0.0, 0.1,
                                      NT_DISTANCE,
                                      .attachedplayer = target,
                                      .testlos = 1
                                  );
    }
    else
    {
        DestroyDynamic3DTextLabel(NameTag[viewer][target]);

        NameTag[viewer][target] = CreateDynamic3DTextLabel(
                                      labeltext,
                                      finalColor,
                                      0.0, 0.0, 0.1,
                                      NT_DISTANCE,
                                      .attachedplayer = target,
                                      .testlos = 1
                                  );
    }

    return 1;
}

stock RefreshNametagFor(target)
{
    foreach (new viewer : Player)
    {
        if (viewer == target) continue;
        UpdateOneNametag(viewer, target);
    }
}

stock OnPlayerCompanyChange(playerid)
{
    RefreshNametagFor(playerid);
}

stock OnPlayerClanChange(playerid)
{
    RefreshNametagFor(playerid);
}

public UpdateNameTag(playerid)
{
    foreach (new v : Player)
    {
        if (IsPlayerConnected(v) && v != playerid)
        {
            UpdateOneNametag(v, playerid);
            UpdateOneNametag(playerid, v);
        }
    }
    return 1;
}

hook OnPlayerStreamIn(playerid, forplayerid)
{
    // if player is on duty, let it stream
    new bool:canStream = false;
    if (Player[playerid][Duty] == 1)
    {
        canStream = true;
    }
    else
    {
        canStream = false;
    }
    ShowPlayerNameTagForPlayer(forplayerid, playerid, canStream);
    UpdateOneNametag(forplayerid, playerid);
    return 1;
}

hook OnPlayerStreamOut(playerid, forplayerid)
{
    if (IsValidDynamic3DTextLabel(NameTag[forplayerid][playerid]))
        UpdateDynamic3DTextLabelText(NameTag[forplayerid][playerid], 0, ""); // invisible

    return 1;
}

#else

#define NAMETAG_NAME_LIMIT 24
#define NAMETAG_ACRONYM_LIMIT 6

stock Nametag_IsAllowedChar(c)
{
    if ('0' <= c <= '9')
        return 1;
    if ('A' <= c <= 'Z')
        return 1;
    if ('a' <= c <= 'z')
        return 1;

    switch (c)
    {
        case '[', ']', '(', ')', '$', '@', '.', '_', '=':
            return 1;
    }
    return 0;
}

stock Nametag_Sanitize(const src[], dest[], len)
{
    new j;

    if (len < 1)
        return 0;

    for (new i; src[i] != '\0' && j < len - 1; i++)
    {
        new c = src[i];
        if (c == ' ')
            c = '_';
        if (!Nametag_IsAllowedChar(c))
            continue;
        dest[j++] = c;
    }
    dest[j] = '\0';
    return j;
}

// SA-MP already draws "name (id)" on every nametag, so the id only goes into
// the name itself (withId) when the plain name is taken by another player.
stock BuildDisplayName(playerid, dest[], len, bool:withId = false)
{
    new raw[MAX_PLAYER_NAME + 1], nick[MAX_PLAYER_NAME + 1];
    new acrRaw[32], acr[16], prefix[16], tail[8];

    dest[0] = '\0';
    if (len < 4)
        return 0;

    if (PlayerClan[playerid][ClanNickname][0] != '\0')
        strcopy(raw, PlayerClan[playerid][ClanNickname], sizeof raw);
    else
        GetAccountName(playerid, raw, sizeof raw);

    Nametag_Sanitize(raw, nick, sizeof nick);

    prefix[0] = '\0';
    if (PlayerRank[playerid][Acronym][0] != '\0')
    {
        strcopy(acrRaw, PlayerRank[playerid][Acronym], sizeof acrRaw);
        Nametag_Sanitize(acrRaw, acr, sizeof acr);
        if (strlen(acr) > NAMETAG_ACRONYM_LIMIT)
            acr[NAMETAG_ACRONYM_LIMIT] = '\0';
        if (acr[0] != '\0')
            format(prefix, sizeof prefix, "%s_", acr);
    }

    tail[0] = '\0';
    if (withId)
        format(tail, sizeof tail, "(%d)", playerid);

    new limit = NAMETAG_NAME_LIMIT;
    if (len - 1 < limit)
        limit = len - 1;

    new prefixLen = strlen(prefix);
    new tailLen = strlen(tail);
    new nickRoom = limit - prefixLen - tailLen;

    if (nickRoom < 1)
    {
        prefix[0] = '\0';
        nickRoom = limit - tailLen;
    }

    if (nick[0] == '\0')
        strcopy(nick, "ID", sizeof nick);

    if (nickRoom > 0 && strlen(nick) > nickRoom)
        nick[nickRoom] = '\0';
    else if (nickRoom < 1)
        nick[0] = '\0';

    if (nick[0] == '\0')
        format(dest, len, "ID%d", playerid);
    else
        format(dest, len, "%s%s%s", prefix, nick, tail);

    if (strlen(dest) < 3)
        format(dest, len, "ID%d", playerid);

    if (strlen(dest) > limit)
        dest[limit] = '\0';

    return 1;
}

stock ShowNativeNametags(playerid)
{
    foreach (new i : Player)
    {
        if (i == playerid)
            continue;

        ShowPlayerNameTagForPlayer(i, playerid, true);
        ShowPlayerNameTagForPlayer(playerid, i, true);
    }
    return 1;
}

stock ApplyDisplayName(playerid)
{
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged])
        return 0;

    new built[MAX_PLAYER_NAME + 1], current[MAX_PLAYER_NAME + 1];
    BuildDisplayName(playerid, built, sizeof built);
    GetPlayerName(playerid, current, sizeof current);

    if (strcmp(current, built, true) != 0)
    {
        new result = SetPlayerName(playerid, built);
        if (result == -1)
        {
            // Name taken (same clan nickname as someone online): add the id.
            BuildDisplayName(playerid, built, sizeof built, true);
            if (strcmp(current, built, true) != 0)
                result = SetPlayerName(playerid, built);
        }
        if (result == -1)
            printf("[nametag] setplayername failed id %d (%s)", playerid, built);
    }

    ShowNativeNametags(playerid);
    return 1;
}

stock RefreshNametagFor(target)
{
    return ApplyDisplayName(target);
}

stock OnPlayerCompanyChange(playerid)
{
    return RefreshNametagFor(playerid);
}

stock OnPlayerClanChange(playerid)
{
    return RefreshNametagFor(playerid);
}

public UpdateNameTag(playerid)
{
    ApplyDisplayName(playerid);
    return 1;
}

#endif
