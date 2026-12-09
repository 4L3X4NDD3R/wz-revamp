#include <pp-hooks>

forward AssignBoundariesAfterLogin(playerid);
forward OnLoadPlayerClanData(playerid);
forward OnLoadPlayerSubdivisionData(playerid);
forward OnLoadPlayerClanRank(playerid);
forward OnConnectQuery(playerid);
forward OnRegisterQuery(playerid);
forward OnLoginQuery(playerid);

new bool:AuthLookupStarted[MAX_PLAYERS];

hook OnPlayerConnect(playerid)
{
    SendClientMessage(playerid, COLOR_GREEN, "Cargando el servidor, espera un momento...");
    AuthLookupStarted[playerid] = false;
    return 1;
}

// Account lookup at class select (not on connect).
hook OnPlayerRequestClass(playerid, classid)
{
    #pragma unused classid

    if (Player[playerid][Logged])
    {
        SendClientMessage(playerid, COLOR_CRIMSON, "Si te has bugeado, clicea en el boton de Spawnear, y si sigues con problemas escribe /debug");
        return 1;
    }

    CefAuth_OnClassSelect(playerid);

    if (AuthLookupStarted[playerid])
        return 1;

    AuthLookupStarted[playerid] = true;
    GetAccountName(playerid, szName, sizeof(szName));
    mysql_format(Connection, szQuery, sizeof(szQuery), "SELECT id, password FROM `users` WHERE `name` = '%e'", szName);
    printf("[DEBUG] Buscando existencia de usuario: '%s'", szName);
    mysql_tquery(Connection, szQuery, "OnConnectQuery", "i", playerid);
    return 1;
}

public OnConnectQuery(playerid)
{
    if (!IsPlayerConnected(playerid) || Player[playerid][Logged])
        return 1;

    if (cache_num_rows() == 0)
    {
        CefAuth_SetMode(playerid, AUTH_MODE_REGISTER);
    }
    else
    {
        cache_get_value_name(0, "password", Player[playerid][Password]);
        CefAuth_SetMode(playerid, AUTH_MODE_LOGIN);
    }
    printf("[DEBUG] OnConnectQuery resultado: %d filas", cache_num_rows());
    return 1;
}

stock Auth_SubmitRegisterPassword(playerid, const password[])
{
    if (strlen(password) < 6)
    {
        CefAuth_ShowError(playerid, "Minimo 6 caracteres.");
        return 0;
    }

    if (strlen(password) > 32)
    {
        CefAuth_ShowError(playerid, "Maximo 32 caracteres.");
        return 0;
    }

    bcrypt_hash(playerid, "OnPasswordHash", password, BCRYPT_COST);
    return 1;
}

stock Auth_SubmitLoginPassword(playerid, const password[])
{
    bcrypt_verify(playerid, "OnPlayerVerifyPassword", password, Player[playerid][Password]);
    return 1;
}

forward OnPasswordHash(playerid);
public OnPasswordHash(playerid)
{
    new hash[BCRYPT_HASH_LENGTH];
    bcrypt_get_hash(hash);
    strcopy(Player[playerid][Password], hash, sizeof hash);

    GetAccountName(playerid, szName, sizeof(szName));

    new year, month, day, hour, minute, second, datetime[22];
    getdate(year, month, day);
    gettime(hour, minute, second);
    format(datetime, sizeof datetime,
           "%04d-%02d-%02d %02d:%02d:%02d",
           year, month, day, hour, minute, second);

    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "INSERT INTO users (name, password, skin, score, money, admin_level, last_login) \
     VALUES ('%e','%e',287,1,100000,0,'%s') \
     ON DUPLICATE KEY UPDATE \
         id = LAST_INSERT_ID(id), \
         password = VALUES(password), \
         last_login = VALUES(last_login)",
                 szName, hash, datetime);

    mysql_tquery(Connection, szQuery, "OnRegisterQuery", "i", playerid);
    return 1;
}

public OnRegisterQuery(playerid)
{
    if (!IsPlayerConnected(playerid))
        return 1;

    Player[playerid][ID] = cache_insert_id();

    if (Player[playerid][ID] <= 0)
    {
        SendClientMessage(playerid, -1,
                          "{FF0000}[WZ] Error interno al guardar tu cuenta.");
        return Kick(playerid);
    }

    GetAccountName(playerid, szName, sizeof(szName));
    SendClientMessage(playerid, -1,
                      "{00FF00}[WZ] Registro exitoso! Cargando tu perfil");

    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "SELECT id, money, skin, score, admin_level, last_login, clan_id, clan_rank, clan_leader, subdivision_id, clan_nickname, discord_name, discord_id, vip_level, kills, deaths, captures, playtime, equipped_banner, heals_given, ammo_given, best_killstreak FROM `users` WHERE `name` = '%e'",
                 szName
                );
    mysql_tquery(Connection, szQuery, "OnLoginQuery", "i", playerid);
    return 1;
}

forward OnPlayerVerifyPassword(playerid, bool:success);
public OnPlayerVerifyPassword(playerid, bool:success)
{
    if (!success)
    {
        Player[playerid][InvalidPass]++;
        if (Player[playerid][InvalidPass] > 1)
        {
            Kick(playerid);
        }
        else
        {
            CefAuth_ShowError(playerid, "Contrasena incorrecta.", 1);
        }
        return 1;
    }

    GetAccountName(playerid, szName, sizeof(szName));
    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "SELECT id, money, skin, score, admin_level, last_login, clan_id, clan_rank, clan_leader, subdivision_id, clan_nickname, discord_name, discord_id, vip_level, kills, deaths, captures, playtime, equipped_banner, heals_given, ammo_given, best_killstreak FROM `users` WHERE `name` = '%e'",
                 szName
                );
    printf("[DEBUG] QUERY LOGIN: %s", szQuery);
    mysql_tquery(Connection, szQuery, "OnLoginQuery", "i", playerid);
    return 1;
}

public OnLoginQuery(playerid)
{
    if (!IsPlayerConnected(playerid))
        return 1;

    if (TimerConnection[playerid] != -1)
    {
        KillTimer(TimerConnection[playerid]);
        TimerConnection[playerid] = -1;
    }

    if (!cache_num_rows())
    {
        print("[DEBUG] La consulta NO devolvio resultados");
        Kick(playerid);
        return 1;
    }

    new discordName[MAX_PLAYER_NAME], discordId[256];
    cache_get_value_name_int(0, "id", Player[playerid][ID]);
    cache_get_value_name_int(0, "money", Player[playerid][Money]);
    cache_get_value_name_int(0, "skin", Player[playerid][Skin]);
    cache_get_value_name_int(0, "score", Player[playerid][Score]);
    cache_get_value_name_int(0, "admin_level", Player[playerid][AdminLevel]);
    cache_get_value_name(0, "last_login", Player[playerid][LastLogin]);
    cache_get_value_name_int(0, "clan_id", PlayerClan[playerid][ClanID]);
    cache_get_value_name_int(0, "clan_rank", PlayerClan[playerid][ClanRank]);
    cache_get_value_name_int(0, "clan_leader", PlayerClan[playerid][ClanLeader]);
    cache_get_value_name_int(0, "subdivision_id", Player[playerid][SubdivisionID]);
    cache_get_value_name(0, "clan_nickname", PlayerClan[playerid][ClanNickname]);
    cache_get_value_name(0, "discord_name", discordName);
    cache_get_value_name(0, "discord_id", discordId);
    cache_get_value_name_int(0, "vip_level", Player[playerid][VIPLevel]);
    cache_get_value_name_int(0, "kills", Player[playerid][Kills]);
    cache_get_value_name_int(0, "deaths", Player[playerid][Deaths]);
    cache_get_value_name_int(0, "captures", Player[playerid][Captures]);
    cache_get_value_name_int(0, "playtime", Player[playerid][Playtime]);
    cache_get_value_name_int(0, "heals_given", Player[playerid][HealsGiven]);
    cache_get_value_name_int(0, "ammo_given", Player[playerid][AmmoGiven]);
    cache_get_value_name_int(0, "best_killstreak", Player[playerid][BestKillStreak]);

    new bool:isBannerNull;
    cache_is_value_name_null(0, "equipped_banner", isBannerNull);
    if (isBannerNull)
        format(Player[playerid][EquippedBanner], 32, "warzone");
    else
        cache_get_value_name(0, "equipped_banner", Player[playerid][EquippedBanner]);

    if (Player[playerid][EquippedBanner][0] == '\0')
        format(Player[playerid][EquippedBanner], 32, "warzone");

    new bool:isNickNull;
    cache_is_value_name_null(0, "clan_nickname", isNickNull);
    if (isNickNull)
    {
        GetAccountName(playerid, szName, sizeof(szName));
        format(PlayerClan[playerid][ClanNickname], MAX_PLAYER_NAME, "%s", szName);
    }

    if (Player[playerid][Skin] == 0)
        Player[playerid][Skin] = 287;

    if (PlayerClan[playerid][ClanID] <= 0)
        ClanSkins_ValidatePlayerSkin(playerid);

    Player[playerid][Logged] = true;
    InitPlaytimeSession(playerid);
    CefAuth_Close(playerid);
    WzUi_SetChatVisible(playerid, true);
    WzChat_Enable(playerid);
    WzHud_OnLogin(playerid);
    CallingCards_LoadPlayer(playerid);
    Perks_LoadPlayer(playerid);

    printf("[DEBUG] ID del jugador, %d", Player[playerid][ID]);
    GetPlayerName(playerid, szName, sizeof(szName));
    printf("Nombre del jugador, %s", szName);
    printf("ClanID del jugador, %d", PlayerClan[playerid][ClanID]);

    if (PlayerClan[playerid][ClanID] > 0)
    {
        format(szQuery, sizeof(szQuery), "SELECT * FROM clans WHERE id = %d LIMIT 1", PlayerClan[playerid][ClanID]);
        mysql_tquery(Connection, szQuery, "OnLoadPlayerClanData", "i", playerid);
    }
    if (Player[playerid][SubdivisionID] > 0)
    {
        format(szQuery, sizeof(szQuery), "SELECT * FROM clan_subdivisions WHERE id = %d LIMIT 1", Player[playerid][SubdivisionID]);
        mysql_tquery(Connection, szQuery, "OnLoadPlayerSubdivisionData", "i", playerid);
    }
    else
    {
        printf("[DEBUG] El jugador %s no pertenece a un clan, cargando spawn por defecto.", szName);
        Spawn(playerid);
        StopAudioStreamForPlayer(playerid);
    }

    format(szString, sizeof szString, "Bienvenido %s, ultima conexion: {FF5555}%s", szName, Player[playerid][LastLogin]);
    SendClientMessage(playerid, -1, szString);

    if (Player[playerid][Logged])
    {
        OnlinePlayers++;
        AssignBoundariesAfterLogin(playerid);
        format(szString, sizeof szString, "%s se ha conectado al servidor (%d jugadores en linea)", szName, OnlinePlayers);
        SendClientMessageToAll(COLOR_CRIMSON, szString);
    }

    if (PlayerClan[playerid][ClanID] <= 0)
        RefreshNametagFor(playerid);

    return 1;
}

public OnLoadPlayerClanData(playerid)
{
    printf("[DEBUG] OnLoadPlayerClanData: %d", playerid);
    if (!cache_num_rows())
    {
        RefreshNametagFor(playerid);
        return 0;
    }

    printf("[DEBUG] Cargando datos del clan para %d", playerid);
    new color[12];

    cache_get_value_name_int(0, "skin", PlayerClan[playerid][ClanSkin]);
    cache_get_value_name(0, "name", PlayerClan[playerid][ClanName]);
    cache_get_value_name(0, "tag", PlayerClan[playerid][ClanTag]);
    cache_get_value_name(0, "color", color);

    PlayerClan[playerid][ClanColor] = HexToInt(color);

    cache_get_value_name_float(0, "spawn_x", PlayerClan[playerid][ClanSpawnX]);
    cache_get_value_name_float(0, "spawn_y", PlayerClan[playerid][ClanSpawnY]);
    cache_get_value_name_float(0, "spawn_z", PlayerClan[playerid][ClanSpawnZ]);
    cache_get_value_name_float(0, "spawn_angle", PlayerClan[playerid][ClanSpawnA]);

    printf("[DEBUG] Fallback spawn loaded from clans table: (%.2f, %.2f, %.2f, %.2f)",
        PlayerClan[playerid][ClanSpawnX], PlayerClan[playerid][ClanSpawnY],
        PlayerClan[playerid][ClanSpawnZ], PlayerClan[playerid][ClanSpawnA]);

    LoadClanSpawnForBoundaryAsync(playerid, PlayerClan[playerid][ClanID]);

    format(szQuery, sizeof(szQuery),
           "SELECT id, clan_id, name, level, acronym FROM clan_ranks WHERE id = %d LIMIT 1",
           PlayerClan[playerid][ClanRank]
          );
    mysql_tquery(Connection, szQuery, "OnLoadPlayerClanRank", "i", playerid);
    return 1;
}

public OnLoadPlayerSubdivisionData(playerid)
{
    if (!cache_num_rows())
    {
        PlayerSubdivision[playerid][ID] = 0;
        return 1;
    }

    cache_get_value_name_int(0, "id", PlayerSubdivision[playerid][ID]);
    cache_get_value_name_int(0, "clan_id", PlayerSubdivision[playerid][ClanID]);
    cache_get_value_name(0, "name", PlayerSubdivision[playerid][Name]);
    cache_get_value_name(0, "acronym", PlayerSubdivision[playerid][Acronym]);
    cache_get_value_name_int(0, "type", PlayerSubdivision[playerid][Type]);
    return 1;
}

public OnLoadPlayerClanRank(playerid)
{
    printf("[DEBUG] OnLoadPlayerClanRank: %d", playerid);

    if (!cache_num_rows())
    {
        GetPlayerName(playerid, szName, sizeof(szName));
        printf("[ERROR] No se encontro el rango ID %d para el jugador %s",
               PlayerClan[playerid][ClanRank], szName
              );
        RefreshNametagFor(playerid);
        ClanSkins_LoadForPlayer(playerid);
        return 1;
    }

    cache_get_value_name_int(0, "id", PlayerRank[playerid][ID]);
    cache_get_value_name_int(0, "clan_id", PlayerRank[playerid][ClanID]);
    cache_get_value_name(0, "name", PlayerRank[playerid][Name]);
    cache_get_value_name_int(0, "level", PlayerRank[playerid][Level]);
    cache_get_value_name(0, "acronym", PlayerRank[playerid][Acronym]);

    RefreshNametagFor(playerid);
    ClanSkins_LoadForPlayer(playerid);
    return 1;
}
