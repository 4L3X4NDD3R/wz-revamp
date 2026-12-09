#include <pp-hooks>

#define TOP_SIZE 10
#define TOP_BROADCAST_MS (300000)
#define TOP_BROADCAST_SHOW (5)

forward CefTops_Open(playerid);
forward BroadcastRandomTop();

enum E_TOP_CATEGORY
{
    TOP_KILLS = 0,
    TOP_CAPTURES,
    TOP_SCORE,
    TOP_MONEY,
    TOP_PLAYTIME
}

enum E_TOP_ENTRY
{
    TopName[MAX_PLAYER_NAME],
    TopValue,
    TopExtra // deaths for TOP_KILLS (K/D display)
}

new TopKills[TOP_SIZE][E_TOP_ENTRY];
new TopCaptures[TOP_SIZE][E_TOP_ENTRY];
new TopScore[TOP_SIZE][E_TOP_ENTRY];
new TopMoney[TOP_SIZE][E_TOP_ENTRY];
new TopPlaytime[TOP_SIZE][E_TOP_ENTRY];
new TopBroadcastTimer = 0;

stock ClearTopCategory(E_TOP_CATEGORY:category)
{
    for (new i = 0; i < TOP_SIZE; i++)
    {
        switch (category)
        {
            case TOP_KILLS:
            {
                TopKills[i][TopName][0] = EOS;
                TopKills[i][TopValue] = 0;
                TopKills[i][TopExtra] = 0;
            }
            case TOP_CAPTURES:
            {
                TopCaptures[i][TopName][0] = EOS;
                TopCaptures[i][TopValue] = 0;
                TopCaptures[i][TopExtra] = 0;
            }
            case TOP_SCORE:
            {
                TopScore[i][TopName][0] = EOS;
                TopScore[i][TopValue] = 0;
                TopScore[i][TopExtra] = 0;
            }
            case TOP_MONEY:
            {
                TopMoney[i][TopName][0] = EOS;
                TopMoney[i][TopValue] = 0;
                TopMoney[i][TopExtra] = 0;
            }
            case TOP_PLAYTIME:
            {
                TopPlaytime[i][TopName][0] = EOS;
                TopPlaytime[i][TopValue] = 0;
                TopPlaytime[i][TopExtra] = 0;
            }
        }
    }
}

stock SortTopCategory(E_TOP_CATEGORY:category)
{
    for (new i = 0; i < TOP_SIZE - 1; i++)
    {
        for (new j = 0; j < TOP_SIZE - i - 1; j++)
        {
            new valueA, valueB;
            new nameA[MAX_PLAYER_NAME], nameB[MAX_PLAYER_NAME];
            new extraA, extraB;

            switch (category)
            {
                case TOP_KILLS:
                {
                    valueA = TopKills[j][TopValue];
                    valueB = TopKills[j + 1][TopValue];
                    format(nameA, sizeof nameA, "%s", TopKills[j][TopName]);
                    format(nameB, sizeof nameB, "%s", TopKills[j + 1][TopName]);
                    extraA = TopKills[j][TopExtra];
                    extraB = TopKills[j + 1][TopExtra];
                }
                case TOP_CAPTURES:
                {
                    valueA = TopCaptures[j][TopValue];
                    valueB = TopCaptures[j + 1][TopValue];
                    format(nameA, sizeof nameA, "%s", TopCaptures[j][TopName]);
                    format(nameB, sizeof nameB, "%s", TopCaptures[j + 1][TopName]);
                    extraA = TopCaptures[j][TopExtra];
                    extraB = TopCaptures[j + 1][TopExtra];
                }
                case TOP_SCORE:
                {
                    valueA = TopScore[j][TopValue];
                    valueB = TopScore[j + 1][TopValue];
                    format(nameA, sizeof nameA, "%s", TopScore[j][TopName]);
                    format(nameB, sizeof nameB, "%s", TopScore[j + 1][TopName]);
                    extraA = TopScore[j][TopExtra];
                    extraB = TopScore[j + 1][TopExtra];
                }
                case TOP_MONEY:
                {
                    valueA = TopMoney[j][TopValue];
                    valueB = TopMoney[j + 1][TopValue];
                    format(nameA, sizeof nameA, "%s", TopMoney[j][TopName]);
                    format(nameB, sizeof nameB, "%s", TopMoney[j + 1][TopName]);
                    extraA = TopMoney[j][TopExtra];
                    extraB = TopMoney[j + 1][TopExtra];
                }
                case TOP_PLAYTIME:
                {
                    valueA = TopPlaytime[j][TopValue];
                    valueB = TopPlaytime[j + 1][TopValue];
                    format(nameA, sizeof nameA, "%s", TopPlaytime[j][TopName]);
                    format(nameB, sizeof nameB, "%s", TopPlaytime[j + 1][TopName]);
                    extraA = TopPlaytime[j][TopExtra];
                    extraB = TopPlaytime[j + 1][TopExtra];
                }
            }

            // Empty slots sink; otherwise descending by value.
            new bool:swap = false;
            if (nameA[0] == EOS && nameB[0] != EOS)
                swap = true;
            else if (nameA[0] != EOS && nameB[0] != EOS && valueA < valueB)
                swap = true;

            if (swap)
            {
                switch (category)
                {
                    case TOP_KILLS:
                    {
                        format(TopKills[j][TopName], MAX_PLAYER_NAME, "%s", nameB);
                        TopKills[j][TopValue] = valueB;
                        TopKills[j][TopExtra] = extraB;
                        format(TopKills[j + 1][TopName], MAX_PLAYER_NAME, "%s", nameA);
                        TopKills[j + 1][TopValue] = valueA;
                        TopKills[j + 1][TopExtra] = extraA;
                    }
                    case TOP_CAPTURES:
                    {
                        format(TopCaptures[j][TopName], MAX_PLAYER_NAME, "%s", nameB);
                        TopCaptures[j][TopValue] = valueB;
                        TopCaptures[j][TopExtra] = extraB;
                        format(TopCaptures[j + 1][TopName], MAX_PLAYER_NAME, "%s", nameA);
                        TopCaptures[j + 1][TopValue] = valueA;
                        TopCaptures[j + 1][TopExtra] = extraA;
                    }
                    case TOP_SCORE:
                    {
                        format(TopScore[j][TopName], MAX_PLAYER_NAME, "%s", nameB);
                        TopScore[j][TopValue] = valueB;
                        TopScore[j][TopExtra] = extraB;
                        format(TopScore[j + 1][TopName], MAX_PLAYER_NAME, "%s", nameA);
                        TopScore[j + 1][TopValue] = valueA;
                        TopScore[j + 1][TopExtra] = extraA;
                    }
                    case TOP_MONEY:
                    {
                        format(TopMoney[j][TopName], MAX_PLAYER_NAME, "%s", nameB);
                        TopMoney[j][TopValue] = valueB;
                        TopMoney[j][TopExtra] = extraB;
                        format(TopMoney[j + 1][TopName], MAX_PLAYER_NAME, "%s", nameA);
                        TopMoney[j + 1][TopValue] = valueA;
                        TopMoney[j + 1][TopExtra] = extraA;
                    }
                    case TOP_PLAYTIME:
                    {
                        format(TopPlaytime[j][TopName], MAX_PLAYER_NAME, "%s", nameB);
                        TopPlaytime[j][TopValue] = valueB;
                        TopPlaytime[j][TopExtra] = extraB;
                        format(TopPlaytime[j + 1][TopName], MAX_PLAYER_NAME, "%s", nameA);
                        TopPlaytime[j + 1][TopValue] = valueA;
                        TopPlaytime[j + 1][TopExtra] = extraA;
                    }
                }
            }
        }
    }
}

// Mirror session/DB value into the in-memory top. Never invents a counter.
stock UpdateTopEntry(E_TOP_CATEGORY:category, const name[], value, extra = 0)
{
    if (name[0] == EOS)
        return 0;

    new existing = -1;
    for (new i = 0; i < TOP_SIZE; i++)
    {
        new bool:match = false;
        switch (category)
        {
            case TOP_KILLS: match = (TopKills[i][TopName][0] != EOS && !strcmp(TopKills[i][TopName], name, true));
            case TOP_CAPTURES: match = (TopCaptures[i][TopName][0] != EOS && !strcmp(TopCaptures[i][TopName], name, true));
            case TOP_SCORE: match = (TopScore[i][TopName][0] != EOS && !strcmp(TopScore[i][TopName], name, true));
            case TOP_MONEY: match = (TopMoney[i][TopName][0] != EOS && !strcmp(TopMoney[i][TopName], name, true));
            case TOP_PLAYTIME: match = (TopPlaytime[i][TopName][0] != EOS && !strcmp(TopPlaytime[i][TopName], name, true));
        }
        if (match)
        {
            existing = i;
            break;
        }
    }

    if (existing != -1)
    {
        switch (category)
        {
            case TOP_KILLS:
            {
                TopKills[existing][TopValue] = value;
                TopKills[existing][TopExtra] = extra;
            }
            case TOP_CAPTURES:
            {
                TopCaptures[existing][TopValue] = value;
            }
            case TOP_SCORE:
            {
                TopScore[existing][TopValue] = value;
            }
            case TOP_MONEY:
            {
                TopMoney[existing][TopValue] = value;
            }
            case TOP_PLAYTIME:
            {
                TopPlaytime[existing][TopValue] = value;
            }
        }
        SortTopCategory(category);
        return 1;
    }

    // Not in list - only insert if better than last slot (or empty slot exists).
    new lastValue = 0;
    new bool:lastEmpty = true;
    switch (category)
    {
        case TOP_KILLS:
        {
            lastEmpty = (TopKills[TOP_SIZE - 1][TopName][0] == EOS);
            lastValue = TopKills[TOP_SIZE - 1][TopValue];
        }
        case TOP_CAPTURES:
        {
            lastEmpty = (TopCaptures[TOP_SIZE - 1][TopName][0] == EOS);
            lastValue = TopCaptures[TOP_SIZE - 1][TopValue];
        }
        case TOP_SCORE:
        {
            lastEmpty = (TopScore[TOP_SIZE - 1][TopName][0] == EOS);
            lastValue = TopScore[TOP_SIZE - 1][TopValue];
        }
        case TOP_MONEY:
        {
            lastEmpty = (TopMoney[TOP_SIZE - 1][TopName][0] == EOS);
            lastValue = TopMoney[TOP_SIZE - 1][TopValue];
        }
        case TOP_PLAYTIME:
        {
            lastEmpty = (TopPlaytime[TOP_SIZE - 1][TopName][0] == EOS);
            lastValue = TopPlaytime[TOP_SIZE - 1][TopValue];
        }
    }

    if (!lastEmpty && value <= lastValue)
        return 0;

    // Write into last slot then sort.
    switch (category)
    {
        case TOP_KILLS:
        {
            format(TopKills[TOP_SIZE - 1][TopName], MAX_PLAYER_NAME, "%s", name);
            TopKills[TOP_SIZE - 1][TopValue] = value;
            TopKills[TOP_SIZE - 1][TopExtra] = extra;
        }
        case TOP_CAPTURES:
        {
            format(TopCaptures[TOP_SIZE - 1][TopName], MAX_PLAYER_NAME, "%s", name);
            TopCaptures[TOP_SIZE - 1][TopValue] = value;
            TopCaptures[TOP_SIZE - 1][TopExtra] = 0;
        }
        case TOP_SCORE:
        {
            format(TopScore[TOP_SIZE - 1][TopName], MAX_PLAYER_NAME, "%s", name);
            TopScore[TOP_SIZE - 1][TopValue] = value;
            TopScore[TOP_SIZE - 1][TopExtra] = 0;
        }
        case TOP_MONEY:
        {
            format(TopMoney[TOP_SIZE - 1][TopName], MAX_PLAYER_NAME, "%s", name);
            TopMoney[TOP_SIZE - 1][TopValue] = value;
            TopMoney[TOP_SIZE - 1][TopExtra] = 0;
        }
        case TOP_PLAYTIME:
        {
            format(TopPlaytime[TOP_SIZE - 1][TopName], MAX_PLAYER_NAME, "%s", name);
            TopPlaytime[TOP_SIZE - 1][TopValue] = value;
            TopPlaytime[TOP_SIZE - 1][TopExtra] = 0;
        }
    }
    SortTopCategory(category);
    return 1;
}

// Update deaths field for a name already in top killers (K/D). Does not invent kills.
stock RefreshTopKillsDeaths(const name[], deaths)
{
    if (name[0] == EOS)
        return 0;

    for (new i = 0; i < TOP_SIZE; i++)
    {
        if (TopKills[i][TopName][0] != EOS && !strcmp(TopKills[i][TopName], name, true))
        {
            TopKills[i][TopExtra] = deaths;
            return 1;
        }
    }
    return 0;
}

stock SyncPlayerEconomyTops(playerid)
{
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged])
        return 0;

    new name[MAX_PLAYER_NAME];
    GetAccountName(playerid, name, sizeof name);
    UpdateTopEntry(TOP_SCORE, name, GetPlayerScore(playerid));
    UpdateTopEntry(TOP_MONEY, name, GetPlayerMoney(playerid));
    return 1;
}

stock BuildTopsPayload(output[], len)
{
    new piece[96];
    output[0] = EOS;
    strcat(output, "K", len);

    for (new i = 0; i < TOP_SIZE; i++)
    {
        if (TopKills[i][TopName][0] == EOS)
            break;
        format(piece, sizeof piece, ";%s|%d|%d",
            TopKills[i][TopName], TopKills[i][TopValue], TopKills[i][TopExtra]);
        strcat(output, piece, len);
    }

    strcat(output, "#C", len);
    for (new i = 0; i < TOP_SIZE; i++)
    {
        if (TopCaptures[i][TopName][0] == EOS)
            break;
        format(piece, sizeof piece, ";%s|%d",
            TopCaptures[i][TopName], TopCaptures[i][TopValue]);
        strcat(output, piece, len);
    }

    strcat(output, "#S", len);
    for (new i = 0; i < TOP_SIZE; i++)
    {
        if (TopScore[i][TopName][0] == EOS)
            break;
        format(piece, sizeof piece, ";%s|%d",
            TopScore[i][TopName], TopScore[i][TopValue]);
        strcat(output, piece, len);
    }

    strcat(output, "#M", len);
    for (new i = 0; i < TOP_SIZE; i++)
    {
        if (TopMoney[i][TopName][0] == EOS)
            break;
        format(piece, sizeof piece, ";%s|%d",
            TopMoney[i][TopName], TopMoney[i][TopValue]);
        strcat(output, piece, len);
    }

    strcat(output, "#P", len);
    for (new i = 0; i < TOP_SIZE; i++)
    {
        if (TopPlaytime[i][TopName][0] == EOS)
            break;
        format(piece, sizeof piece, ";%s|%d",
            TopPlaytime[i][TopName], TopPlaytime[i][TopValue]);
        strcat(output, piece, len);
    }
    return 1;
}

forward LoadTopsFromDB();
public LoadTopsFromDB()
{
    ClearTopCategory(TOP_KILLS);
    ClearTopCategory(TOP_CAPTURES);
    ClearTopCategory(TOP_SCORE);
    ClearTopCategory(TOP_MONEY);
    ClearTopCategory(TOP_PLAYTIME);

    yield 1;
    await mysql_aquery(Connection,
        "SELECT name, kills, deaths FROM users ORDER BY kills DESC, deaths ASC LIMIT 10");

    new rows = cache_num_rows();
    for (new i = 0; i < rows && i < TOP_SIZE; i++)
    {
        cache_get_value_name(i, "name", TopKills[i][TopName], MAX_PLAYER_NAME);
        cache_get_value_name_int(i, "kills", TopKills[i][TopValue]);
        cache_get_value_name_int(i, "deaths", TopKills[i][TopExtra]);
    }

    await mysql_aquery(Connection,
        "SELECT name, captures FROM users ORDER BY captures DESC LIMIT 10");

    rows = cache_num_rows();
    for (new i = 0; i < rows && i < TOP_SIZE; i++)
    {
        cache_get_value_name(i, "name", TopCaptures[i][TopName], MAX_PLAYER_NAME);
        cache_get_value_name_int(i, "captures", TopCaptures[i][TopValue]);
    }

    await mysql_aquery(Connection,
        "SELECT name, score FROM users ORDER BY score DESC LIMIT 10");

    rows = cache_num_rows();
    for (new i = 0; i < rows && i < TOP_SIZE; i++)
    {
        cache_get_value_name(i, "name", TopScore[i][TopName], MAX_PLAYER_NAME);
        cache_get_value_name_int(i, "score", TopScore[i][TopValue]);
    }

    await mysql_aquery(Connection,
        "SELECT name, money FROM users ORDER BY money DESC LIMIT 10");

    rows = cache_num_rows();
    for (new i = 0; i < rows && i < TOP_SIZE; i++)
    {
        cache_get_value_name(i, "name", TopMoney[i][TopName], MAX_PLAYER_NAME);
        cache_get_value_name_int(i, "money", TopMoney[i][TopValue]);
    }

    await mysql_aquery(Connection,
        "SELECT name, playtime FROM users ORDER BY playtime DESC LIMIT 10");

    rows = cache_num_rows();
    for (new i = 0; i < rows && i < TOP_SIZE; i++)
    {
        cache_get_value_name(i, "name", TopPlaytime[i][TopName], MAX_PLAYER_NAME);
        cache_get_value_name_int(i, "playtime", TopPlaytime[i][TopValue]);
    }

    print("[TOPS] lifetime tops loaded from database");
    return 1;
}

hook OnGameModeInit()
{
    TopBroadcastTimer = SetTimer("BroadcastRandomTop", TOP_BROADCAST_MS, true);
    return 1;
}

hook OnGameModeExit()
{
    if (TopBroadcastTimer != 0)
    {
        KillTimer(TopBroadcastTimer);
        TopBroadcastTimer = 0;
    }
    return 1;
}

stock FormatTopBroadcastValue(E_TOP_CATEGORY:category, value, output[], len)
{
    if (category == TOP_MONEY)
        format(output, len, "$%d", value);
    else
        format(output, len, "%d", value);
}

stock GetTopBroadcastTitle(E_TOP_CATEGORY:category, output[], len)
{
    switch (category)
    {
        case TOP_KILLS:
            format(output, len, "Top Killers");
        case TOP_CAPTURES:
            format(output, len, "Top Capturadores");
        case TOP_SCORE:
            format(output, len, "Top Score");
        case TOP_MONEY:
            format(output, len, "Top Dinero");
        case TOP_PLAYTIME:
            format(output, len, "Top Tiempo");
        default:
            format(output, len, "Top");
    }
}

stock bool:GetTopBroadcastEntry(E_TOP_CATEGORY:category, index, name[], nameLen, &value)
{
    if (index < 0 || index >= TOP_SIZE)
        return false;

    switch (category)
    {
        case TOP_KILLS:
        {
            if (TopKills[index][TopName][0] == EOS)
                return false;
            format(name, nameLen, "%s", TopKills[index][TopName]);
            value = TopKills[index][TopValue];
            return true;
        }
        case TOP_CAPTURES:
        {
            if (TopCaptures[index][TopName][0] == EOS)
                return false;
            format(name, nameLen, "%s", TopCaptures[index][TopName]);
            value = TopCaptures[index][TopValue];
            return true;
        }
        case TOP_SCORE:
        {
            if (TopScore[index][TopName][0] == EOS)
                return false;
            format(name, nameLen, "%s", TopScore[index][TopName]);
            value = TopScore[index][TopValue];
            return true;
        }
        case TOP_MONEY:
        {
            if (TopMoney[index][TopName][0] == EOS)
                return false;
            format(name, nameLen, "%s", TopMoney[index][TopName]);
            value = TopMoney[index][TopValue];
            return true;
        }
        case TOP_PLAYTIME:
        {
            if (TopPlaytime[index][TopName][0] == EOS)
                return false;
            format(name, nameLen, "%s", TopPlaytime[index][TopName]);
            value = TopPlaytime[index][TopValue];
            return true;
        }
    }
    return false;
}

stock BroadcastTopCategory(E_TOP_CATEGORY:category)
{
    new title[24];
    new name[MAX_PLAYER_NAME];
    new valStr[16];
    new piece[72];
    new line1[144];
    new line2[144];
    new value;
    new count;

    GetTopBroadcastTitle(category, title, sizeof title);
    format(line1, sizeof line1, "%s:", title);
    line2[0] = EOS;
    count = 0;

    for (new i = 0; i < TOP_BROADCAST_SHOW; i++)
    {
        if (!GetTopBroadcastEntry(category, i, name, sizeof name, value))
            break;

        FormatTopBroadcastValue(category, value, valStr, sizeof valStr);

        if (i < 3)
        {
            format(piece, sizeof piece, " %d. %s (%s)", i + 1, name, valStr);
            strcat(line1, piece, sizeof line1);
        }
        else if (line2[0] == EOS)
        {
            format(line2, sizeof line2, "%d. %s (%s)", i + 1, name, valStr);
        }
        else
        {
            format(piece, sizeof piece, " %d. %s (%s)", i + 1, name, valStr);
            strcat(line2, piece, sizeof line2);
        }
        count++;
    }

    if (count == 0)
        return 0;

    SendClientMessageToAll(COLOR_GREEN, line1);
    if (count > 3)
        SendClientMessageToAll(COLOR_GREEN, line2);
    return 1;
}

public BroadcastRandomTop()
{
    new E_TOP_CATEGORY:category;
    switch (random(5))
    {
        case 0: category = TOP_KILLS;
        case 1: category = TOP_CAPTURES;
        case 2: category = TOP_SCORE;
        case 3: category = TOP_MONEY;
        default: category = TOP_PLAYTIME;
    }
    BroadcastTopCategory(category);
    return 1;
}

CMD:top(playerid, params[])
{
    #pragma unused params

    if (!Player[playerid][Logged])
        return SendWZMessage(playerid, COLOR_CRIMSON, "Debes estar logueado.");

    CefTops_Open(playerid);
    return 1;
}
