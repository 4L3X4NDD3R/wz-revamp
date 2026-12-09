#include <pp-hooks>

forward SyncPlayerEconomyTops(playerid);
forward CommitPlayerPlaytime(playerid);
forward InitPlaytimeSession(playerid);

enum E_USER_SESSION
{
    ID,
    Password[BCRYPT_HASH_LENGTH],
    Money,
    Skin,
    Score,
    bool:Logged,
    InvalidPass,
    LastLogin[22],
    Clan[8],
    Warnings[8],
    Comp[64],
    E_CLASSES:Class,
    AdminLevel[8],
    bool:NoPM,
    bool:NoGlobal,
    bool:Duty,
    SubdivisionID[8],
    VIPLevel,
    Kills,
    Deaths,
    Captures,
    Playtime,
    EquippedBanner[32],
    HealsGiven,
    AmmoGiven,
    BestKillStreak,
    AccountName[MAX_PLAYER_NAME],
}

enum E_PLAYER_CLAN_SESSION
{
    ClanID[8],
    ClanName[32],
    Float:ClanSpawnX,
    Float:ClanSpawnY,
    Float:ClanSpawnZ,
    Float:ClanSpawnA,
    ClanNickname[MAX_PLAYER_NAME],
    ClanRank,
    ClanLeader,
    ClanTag[8],
    ClanColor[12],
    ClanSkin
}

enum E_PLAYER_SUBDIVISION
{
    ID,
    ClanID[8],
    Name[32],
    Level,
    Acronym[32],
    Type
}

enum E_PLAYER_RANK
{
    ID,
    ClanID[8],
    Name[32],
    Level,
    Acronym[32],
}

new Player[MAX_PLAYERS][E_USER_SESSION];
new PlayerClan[MAX_PLAYERS][E_PLAYER_CLAN_SESSION];

// Join name. SetPlayerName replaces the networked name, so saves must use this.
stock GetAccountName(playerid, dest[], len)
{
    if (len > 0)
        dest[0] = '\0';

    if (playerid < 0 || playerid >= MAX_PLAYERS)
        return 0;

    if (Player[playerid][AccountName][0] != '\0')
        return strcopy(dest, Player[playerid][AccountName], len);

    return GetPlayerName(playerid, dest, len);
}
new PlayerRank[MAX_PLAYERS][E_PLAYER_RANK];
new PlayerSubdivision[MAX_PLAYERS][E_PLAYER_SUBDIVISION];
new PlayerVehicle[MAX_PLAYERS];

new szDisconnectReason[3][] =
{
    "Timeout/Crash",
    "Salio",
    "Kick/Ban"
};

hook OnPlayerDisconnect(playerid, reason)
{
    if (Player[playerid][Logged] && Player[playerid][ID] > 0)
    {
        SaveAccount(playerid, true);

        GetAccountName(playerid, szName, sizeof(szName));
        printf("[DEBUG] Guardando cuenta de %s", szName);
    }
    if (Player[playerid][Logged])
    {
        OnlinePlayers--;
        GetPlayerName(playerid, szName, sizeof(szName));
        format(szString, sizeof(szString),
               "%s se ha desconectado del servidor (%d jugadores en linea). Razon: %s",
               szName, OnlinePlayers, szDisconnectReason[reason]);
        SendClientMessageToAll(COLOR_CRIMSON, szString);
    }
    ResetVariables(playerid);
    return 1;
}

hook OnGameModeInit()
{
    SetTimer("SaveAccounts", 300000, true);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    ResetVariables(playerid);
    GetPlayerName(playerid, Player[playerid][AccountName], MAX_PLAYER_NAME);
    return 1;
}

forward ResetVariables(playerid);
public ResetVariables(playerid)
{
    TimerConnection[playerid] = -1;
    Player[playerid][ID] = 0;
    Player[playerid][Money] = 0;
    Player[playerid][Skin] = 0;
    Player[playerid][Score] = 0;
    Player[playerid][Logged] = false;
    Player[playerid][InvalidPass] = 0;
    Player[playerid][LastLogin] = 0;
    Player[playerid][AdminLevel] = 0;
    Player[playerid][Duty] = false;
    Player[playerid][Warnings] = 0;
    Player[playerid][Comp] = 0;
    Player[playerid][Class] = CLASS_NONE;
    Player[playerid][NoPM] = false;
    Player[playerid][NoGlobal] = false;
    Player[playerid][SubdivisionID] = 0;
    Player[playerid][VIPLevel] = 0;
    Player[playerid][Kills] = 0;
    Player[playerid][Deaths] = 0;
    Player[playerid][Captures] = 0;
    Player[playerid][Playtime] = 0;
    format(Player[playerid][EquippedBanner], 32, "warzone");
    Player[playerid][HealsGiven] = 0;
    Player[playerid][AmmoGiven] = 0;
    Player[playerid][BestKillStreak] = 0;
    Player[playerid][AccountName] = 0;
    PlayerClan[playerid][ClanID] = 0;
    PlayerClan[playerid][ClanName] = 0;
    PlayerClan[playerid][ClanTag] = 0;
    PlayerClan[playerid][ClanRank] = 0;
    PlayerClan[playerid][ClanColor] = 0;
    PlayerClan[playerid][ClanLeader] = 0;
    PlayerClan[playerid][ClanNickname] = 0;
    PlayerRank[playerid][ID] = 0;
    PlayerRank[playerid][ClanID] = 0;
    PlayerRank[playerid][Name] = 0;
    PlayerRank[playerid][Level] = 0;
    PlayerRank[playerid][Acronym] = 0;
    PlayerSubdivision[playerid][ID] = 0;
    PlayerSubdivision[playerid][ClanID] = 0;
    PlayerSubdivision[playerid][Name] = 0;
    PlayerSubdivision[playerid][Level] = 0;
    PlayerSubdivision[playerid][Acronym] = 0;
    PlayerSubdivision[playerid][Type] = 0;

    if (PlayerVehicle[playerid] != 0)
    {
        DestroyVehicle(PlayerVehicle[playerid]);
        PlayerVehicle[playerid] = 0;
    }

    return 1;
}

forward SaveAccount(playerid, bool:typeSave);
public SaveAccount(playerid, bool:typeSave)
{
    GetAccountName(playerid, szName, sizeof(szName));
    printf("[DEBUG] Guardando cuenta de %s", szName);

    // 1) Obtener fecha y hora
    new year, month, day, hour, minute, second;
    getdate(year, month, day);
    gettime(hour, minute, second);

    new datetime[22];
    format(datetime, sizeof datetime,
           "%04d-%02d-%02d %02d:%02d:%02d",
           year, month, day, hour, minute, second
          );

    // 2) Preparar ?clan_id? y ?clan_rank? como string "NULL" o el número
    new clanIdStr[8];
    if (PlayerClan[playerid][ClanID] > 0)
    {
        format(clanIdStr, sizeof clanIdStr, "%d", PlayerClan[playerid][ClanID]);
    }
    else
    {
        format(clanIdStr, sizeof clanIdStr, "NULL");
    }

    new clanRankStr[8];
    if (PlayerClan[playerid][ClanRank] > 0)
    {
        format(clanRankStr, sizeof clanRankStr, "%d", PlayerClan[playerid][ClanRank]);
    }
    else
    {
        format(clanRankStr, sizeof clanRankStr, "NULL");
    }

    // Commit AFK-aware playtime before persisting the same session value.
    CommitPlayerPlaytime(playerid);

    // 3) Construir la consulta usando %s para clan_id y clan_rank
    mysql_format(Connection, szQuery, sizeof szQuery,
                 "UPDATE `users` \
            SET `money`          = %d, \
                `skin`           = %d, \
                `score`          = %d, \
                `last_login`     = '%s', \
                `admin_level`    = %d, \
                `clan_id`        = %s, \
                `clan_rank`      = %s, \
                `subdivision_id` = %d, \
                `clan_leader`    = %d, \
                `vip_level`      = %d, \
                `kills`          = %d, \
                `deaths`         = %d, \
                `captures`       = %d, \
                `playtime`       = %d, \
                `equipped_banner` = '%e', \
                `heals_given`    = %d, \
                `ammo_given`     = %d, \
                `best_killstreak` = %d \
          WHERE `id` = %d",
                 GetPlayerMoney(playerid),
                 Player[playerid][Skin],
                 GetPlayerScore(playerid),
                 datetime,
                 Player[playerid][AdminLevel],
                 clanIdStr,
                 clanRankStr,
                 Player[playerid][SubdivisionID],
                 PlayerClan[playerid][ClanLeader],
                 Player[playerid][VIPLevel],
                 Player[playerid][Kills],
                 Player[playerid][Deaths],
                 Player[playerid][Captures],
                 Player[playerid][Playtime],
                 Player[playerid][EquippedBanner],
                 Player[playerid][HealsGiven],
                 Player[playerid][AmmoGiven],
                 Player[playerid][BestKillStreak],
                 Player[playerid][ID]
                );

    printf("[DEBUG] QUERY GUARDAR: %s", szQuery);

    // 4) Enviar la consulta ASÝNCRONA (no bloquea el callback)
    mysql_tquery(Connection, szQuery);

    // Keep score/money tops mirrored from the same session values just persisted.
    SyncPlayerEconomyTops(playerid);

    return 1;
}

forward SaveAccounts(playerid);
public SaveAccounts(playerid)
{
    new savedAccounts = 0, numPlayers = CountPlayers();
    if (numPlayers > 0)
    {
        foreach (new i:Player)
        {
            if (IsConnected(i))
            {
                SaveAccount(i, false);
                savedAccounts++;
            }
        }
        if (numPlayers == savedAccounts && numPlayers > 0)
        {
            printf("Se realiz? de forma exitosa el guardado de %d cuentas", savedAccounts);
        }
        else
        {
            printf("[ALERTA] Se guardaron %d cuentas de %d usuarios conectados", savedAccounts, numPlayers);
        }
    }
}
