#include <pp-hooks>

forward Manual_NoteKill(killerid, victimid);
forward Manual_NoteCapture(playerid);

// Single writer path for lifetime combat kills/deaths. Top mirrors session values only.
stock RecordCombatKill(killerid, victimid, weapon)
{
    if (!IsPlayerConnected(killerid) || !IsPlayerConnected(victimid))
        return 0;

    if (!Player[killerid][Logged] || !Player[victimid][Logged])
        return 0;

    if (Player[killerid][ID] <= 0 || Player[victimid][ID] <= 0)
        return 0;

    Player[killerid][Kills]++;
    Player[victimid][Deaths]++;

    new killerName[MAX_PLAYER_NAME], victimName[MAX_PLAYER_NAME];
    GetAccountName(killerid, killerName, sizeof killerName);
    GetAccountName(victimid, victimName, sizeof victimName);

    UpdateTopEntry(TOP_KILLS, killerName, Player[killerid][Kills], Player[killerid][Deaths]);
    RefreshTopKillsDeaths(victimName, Player[victimid][Deaths]);

    new killerClan = PlayerClan[killerid][ClanID];
    new victimClan = PlayerClan[victimid][ClanID];
    if (killerClan > 0 && victimClan > 0)
    {
        mysql_format(Connection, szQuery, sizeof(szQuery),
                     "INSERT INTO kills (killer_id, victim_id, weapon, killer_clan_id, victim_clan_id) \
                      VALUES (%d, %d, %d, %d, %d)",
                     Player[killerid][ID], Player[victimid][ID], weapon, killerClan, victimClan);
    }
    else if (killerClan > 0)
    {
        mysql_format(Connection, szQuery, sizeof(szQuery),
                     "INSERT INTO kills (killer_id, victim_id, weapon, killer_clan_id, victim_clan_id) \
                      VALUES (%d, %d, %d, %d, NULL)",
                     Player[killerid][ID], Player[victimid][ID], weapon, killerClan);
    }
    else if (victimClan > 0)
    {
        mysql_format(Connection, szQuery, sizeof(szQuery),
                     "INSERT INTO kills (killer_id, victim_id, weapon, killer_clan_id, victim_clan_id) \
                      VALUES (%d, %d, %d, NULL, %d)",
                     Player[killerid][ID], Player[victimid][ID], weapon, victimClan);
    }
    else
    {
        mysql_format(Connection, szQuery, sizeof(szQuery),
                     "INSERT INTO kills (killer_id, victim_id, weapon, killer_clan_id, victim_clan_id) \
                      VALUES (%d, %d, %d, NULL, NULL)",
                     Player[killerid][ID], Player[victimid][ID], weapon);
    }
    mysql_tquery(Connection, szQuery);
    CallingCards_NoteWeaponKill(killerid, weapon);
    CallingCards_TryUnlockAll(killerid);
    CallingCards_TryUnlockAll(victimid);
    Perks_OnCombatKill(killerid, victimid, weapon);
    Manual_NoteKill(killerid, victimid);
    return 1;
}

// Money from new reward sources goes through here so the session value, unlocks and tops stay in sync.
stock Economy_GiveMoney(playerid, amount)
{
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged] || amount == 0)
        return 0;

    GivePlayerMoney(playerid, amount);
    CallingCards_OnMoneyChanged(playerid);
    SyncPlayerEconomyTops(playerid);
    return 1;
}

stock AwardLifetimeCapture(playerid)
{
    if (!IsPlayerConnected(playerid) || !Player[playerid][Logged])
        return 0;

    Player[playerid][Captures]++;

    new name[MAX_PLAYER_NAME];
    GetAccountName(playerid, name, sizeof name);
    UpdateTopEntry(TOP_CAPTURES, name, Player[playerid][Captures]);
    CallingCards_TryUnlockAll(playerid);
    Perks_OnCapture(playerid);
    Manual_NoteCapture(playerid);
    return 1;
}
