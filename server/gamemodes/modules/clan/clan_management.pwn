new ClanMemberNames[MAX_PLAYERS][MAX_PLAYERS][24]; // [viewer][listindex]
new ClanMemberIDs[MAX_PLAYERS][MAX_PLAYERS];       // [viewer][listindex]
new SelectedClanMember[MAX_PLAYERS];
new InvitedToClan[MAX_PLAYERS] = {0};
new InviterID[MAX_PLAYERS] = {0};

enum E_MANAGEMENT_RANK_DATA
{
    ID,
    Level,
    Name[32],
    Acronym[32]
}

enum E_SUBDIVISION_DATA
{
    ID,
    Name[32],
    Type,
    Acronym[32]
}

new ClanManagementRanks[MAX_PLAYERS][MAX_CLAN_RANKS][E_MANAGEMENT_RANK_DATA];
new ClanManagementSubdivisions[MAX_PLAYERS][MAX_CLAN_SUBDIVISIONS][E_SUBDIVISION_DATA];

CMD:invitar(playerid, params[])
{
    if (PlayerClan[playerid][ClanID] == 0) return SendClientMessage(playerid, -1, "No perteneces a ningun clan.");

    new targetid;
    if (sscanf(params, "u", targetid)) return SendClientMessage(playerid, -1, "Uso: /invitar [jugador]");
    if (!IsPlayerConnected(targetid)) return SendClientMessage(playerid, -1, "Ese jugador no esta conectado.");
    if (PlayerClan[targetid][ClanID] != 0) return SendClientMessage(playerid, -1, "Ese jugador ya pertenece a un clan.");

    InvitedToClan[targetid] = PlayerClan[playerid][ClanID];
    InviterID[targetid] = playerid;

    SetPVarInt(playerid, "invite_nickname_dbid", Player[targetid][ID]);

    mysql_format(Connection, szQuery, sizeof(szQuery), "SELECT name FROM clans WHERE id = %d", PlayerClan[playerid][ClanID]);
    yield 1;
    await mysql_aquery(Connection, szQuery);
    if (!IsPlayerConnected(playerid))
        return 1;
    if (!IsPlayerConnected(targetid))
        return 1;

    new clanName[32];
    if (!cache_num_rows()) return SendClientMessage(playerid, -1, "Error: no se encontro el nombre del clan.");

    cache_get_value_name(0, "name", clanName);

    GetPlayerName(playerid, szName, sizeof(szName));
    format(szString, sizeof(szString), "%s te acaba de invitar al clan %s", szName, clanName);
    SendClientMessage(playerid, -1, "Invitacion enviada.");

    new listitem;
    new inputtext[128];
    if (!AwaitDialog(targetid, DIALOG_STYLE_MSGBOX, "Invitacion de clan", szString, "Aceptar", "Rechazar", listitem, inputtext))
    {
        if (IsPlayerConnected(targetid))
        {
            InvitedToClan[targetid] = 0;
            SendClientMessage(targetid, -1, "Has rechazado la invitacion al clan.");
        }
        return 1;
    }
    if (!IsPlayerConnected(targetid))
        return 1;

    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "UPDATE users SET clan_id = %d WHERE id = %d",
                 InvitedToClan[targetid], Player[targetid][ID]);
    mysql_tquery(Connection, szQuery);

    new inviter = InviterID[targetid];
    if (IsPlayerConnected(inviter))
    {
        if (AwaitDialog(inviter, DIALOG_STYLE_INPUT, "Colocar apodo", "Coloca el nuevo apodo del miembro, ejemplo: John Doe. Maximo 24 caracteres. \n{FF0000}El mal uso de apodos puede resultar en un castigo. ", "Aceptar", "Cancelar", listitem, inputtext))
        {
            if (IsPlayerConnected(inviter))
            {
                new dbId = GetPVarInt(inviter, "invite_nickname_dbid");
                new pid = GetPlayerIdByDBId(dbId);

                mysql_format(Connection, szQuery, sizeof szQuery,
                             "UPDATE users SET clan_nickname = '%e' WHERE id = %d",
                             inputtext, dbId);
                mysql_tquery(Connection, szQuery);

                if (pid != INVALID_PLAYER_ID)
                {
                    strcopy(PlayerClan[pid][ClanNickname], inputtext, MAX_PLAYER_NAME);
                    RefreshNametagFor(pid);
                    SendClientMessage(pid, -1, "Tu apodo del clan fue asignado.");
                }

                SendClientMessage(inviter, -1, "Apodo asignado.");
                DeletePVar(inviter, "invite_nickname_dbid");
            }
        }
        else if (IsPlayerConnected(inviter))
        {
            DeletePVar(inviter, "invite_nickname_dbid");
        }
    }

    if (!IsPlayerConnected(targetid))
        return 1;

    PlayerClan[targetid][ClanID] = InvitedToClan[targetid];

    format(szQuery, sizeof(szQuery), "SELECT * FROM clans WHERE id = %d LIMIT 1", PlayerClan[targetid][ClanID]);
    yield 1;
    await mysql_aquery(Connection, szQuery);
    if (!IsPlayerConnected(targetid))
        return 1;
    OnLoadPlayerClanData(targetid);
    ClanSkins_ApplyClanDefault(targetid);

    SendClientMessage(targetid, -1, "Has aceptado la invitacion y ahora perteneces al clan.");
    return 1;
}

CMD:fabandonar(playerid, params[])
{
    if (PlayerClan[playerid][ClanID] <= 0) return SendClientMessage(playerid, -1, "No perteneces a ningun clan.");

    if (Player[playerid][AdminLevel] < 3)
    {
        SendWZMessage(playerid, COLOR_CRIMSON, "Solo los administradores pueden forzar la salida de clanes.");
    }

    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "UPDATE users SET clan_id = 0, clan_rank = 0, clan_leader = 0, subdivision_id = NULL WHERE id = %d",
                 Player[playerid][ID]);
    mysql_tquery(Connection, szQuery);

    PlayerClan[playerid][ClanID]        = 0;
    PlayerClan[playerid][ClanRank]      = 0;
    Player[playerid][SubdivisionID] = 0;
    PlayerClan[playerid][ClanLeader]    = 0;
    PlayerClan[playerid][ClanTag][0]    = '\0';
    PlayerClan[playerid][ClanColor]     = 0;
    PlayerClan[playerid][ClanLeader]    = 0;
    PlayerClan[playerid][ClanNickname]    = '\0';
    PlayerRank[playerid][ID]        = 0;
    PlayerRank[playerid][ClanID]   = '\0';
    PlayerRank[playerid][Name]     = 0;
    PlayerRank[playerid][Level]     = 0;
    PlayerRank[playerid][Acronym]     = 0;
    PlayerClan[playerid][ClanSkin]    = 0;
    PlayerSubdivision[playerid][ID]   = 0;

    Player[playerid][Comp]          = 0;
    ClanSkins_LoadForPlayer(playerid);

    new activeBoundaryID = GetActiveBoundaryID();
    new Float:spawnX, Float:spawnY, Float:spawnZ, Float:spawnAngle;
    GetNoClanSpawnForBoundary(activeBoundaryID, spawnX, spawnY, spawnZ, spawnAngle);
    SetSpawnInfo(playerid, 0, Player[playerid][Skin], spawnX, spawnY, spawnZ, spawnAngle);
    SpawnPlayer(playerid);
    UpdatePlayerMarkers(playerid);
    RefreshNametagFor(playerid);

    SendClientMessage(playerid, -1, "Has abandonado el clan.");
    return 1;
}

CMD:abandonar(playerid, params[])
{
    if (PlayerClan[playerid][ClanID] <= 0) return SendClientMessage(playerid, -1, "No perteneces a ningun clan.");

    if (PlayerClan[playerid][ClanLeader] == 1)
    {
        return SendClientMessage(playerid, -1, "No puedes abandonar el clan siendo lider. Designa un nuevo lider primero.");
    }

    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "UPDATE users SET clan_id = 0, clan_rank = 0, clan_leader = 0, subdivision_id = NULL WHERE id = %d",
                 Player[playerid][ID]);
    mysql_tquery(Connection, szQuery);

    PlayerClan[playerid][ClanID]        = 0;
    PlayerClan[playerid][ClanRank]      = 0;
    Player[playerid][SubdivisionID] = 0;
    PlayerClan[playerid][ClanLeader]    = 0;
    PlayerClan[playerid][ClanTag][0]    = '\0';
    PlayerClan[playerid][ClanColor]     = 0;
    PlayerClan[playerid][ClanLeader]    = 0;
    PlayerClan[playerid][ClanNickname]    = '\0';
    PlayerRank[playerid][ID]        = 0;
    PlayerRank[playerid][ClanID]   = '\0';
    PlayerRank[playerid][Name]     = 0;
    PlayerRank[playerid][Level]     = 0;
    PlayerRank[playerid][Acronym]     = 0;
    PlayerClan[playerid][ClanSkin]    = 0;
    PlayerSubdivision[playerid][ID]   = 0;

    Player[playerid][Comp]          = 0;
    ClanSkins_LoadForPlayer(playerid);

    new activeBoundaryID = GetActiveBoundaryID();
    new Float:spawnX, Float:spawnY, Float:spawnZ, Float:spawnAngle;
    GetNoClanSpawnForBoundary(activeBoundaryID, spawnX, spawnY, spawnZ, spawnAngle);
    SetSpawnInfo(playerid, 0, Player[playerid][Skin], spawnX, spawnY, spawnZ, spawnAngle);
    SpawnPlayer(playerid);
    UpdatePlayerMarkers(playerid);
    RefreshNametagFor(playerid);

    SendClientMessage(playerid, -1, "Has abandonado el clan.");
    return 1;
}

CMD:miembros(playerid, params[])
{
    if (PlayerClan[playerid][ClanID] <= 0 || PlayerClan[playerid][ClanLeader] != 1)
        return SendClientMessage(playerid, -1, "{FF0000}No tienes permiso para gestionar usuarios.");

    printf("[DEBUG] ClanID actual: %d", PlayerClan[playerid][ClanID]);

    mysql_format(Connection, szQuery, sizeof(szQuery),
                 "SELECT u.id, u.name, \
     COALESCE(r.name, 'Sin rango') AS rank_name, \
     COALESCE(s.name, 'Sin subdivision') AS sub_name \
     FROM users u \
     LEFT JOIN clan_ranks r ON u.clan_rank = r.id AND r.clan_id = u.clan_id \
     LEFT JOIN clan_subdivisions s ON u.subdivision_id = s.id AND s.clan_id = u.clan_id \
     WHERE u.clan_id = %d",
                 PlayerClan[playerid][ClanID]);

    printf("[DEBUG] QUERY CARGAR MIEMBROS CLAN: %s", szQuery);

    yield 1;
    await mysql_aquery(Connection, szQuery);
    if (!IsPlayerConnected(playerid))
        return 1;

    new rows = cache_num_rows();
    if (!rows) return SendClientMessage(playerid, -1, "No hay miembros en tu clan.");

    new list[1024] = "";

    for (new i = 0; i < rows; i++)
    {
        new id, name[24], rank[32], subdiv[32];
        cache_get_value_name_int(i, "id", id);
        cache_get_value_name(i, "name", name);
        cache_get_value_name(i, "rank_name", rank);
        cache_get_value_name(i, "sub_name", subdiv);

        ClanMemberIDs[playerid][i] = id;
        format(ClanMemberNames[playerid][i], sizeof(ClanMemberNames[]), "%s (%s | %s)", name, rank, subdiv);
        format(list, sizeof(list), "%s%s\n", list, ClanMemberNames[playerid][i]);
    }

    new listitem;
    new inputtext[128];

    for (;;)
    {
        if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, "Miembros del Clan", list, "Seleccionar", "Cerrar", listitem, inputtext))
            return 1;
        if (!IsPlayerConnected(playerid))
            return 1;

        SelectedClanMember[playerid] = ClanMemberIDs[playerid][listitem];

        new title[64];
        format(title, sizeof(title), "Gestionar: %s", ClanMemberNames[playerid][listitem]);

        if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, title,
                "Cambiar rango\nCambiar subdivision\nCambiar apodo\nDar lider\nExpulsar del clan",
                "Seleccionar", "Volver",
                listitem, inputtext))
            continue;
        if (!IsPlayerConnected(playerid))
            return 1;

        switch (listitem)
        {
            case 0:
            {
                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "SELECT id, name, level, acronym FROM clan_ranks WHERE clan_id = %d ORDER BY level ASC",
                             PlayerClan[playerid][ClanID]);
                yield 1;
                await mysql_aquery(Connection, szQuery);
                if (!IsPlayerConnected(playerid))
                    return 1;

                rows = cache_num_rows();
                if (!rows)
                    return SendClientMessage(playerid, -1, "No hay rangos disponibles.");

                new rankList[512];
                rankList[0] = EOS;

                for (new i = 0; i < rows; i++)
                {
                    cache_get_value_name_int(i, "id",    ClanManagementRanks[playerid][i][ID]);
                    cache_get_value_name_int(i, "level", ClanManagementRanks[playerid][i][Level]);
                    cache_get_value_name(i, "name",      ClanManagementRanks[playerid][i][Name]);
                    cache_get_value_name(i, "acronym",   ClanManagementRanks[playerid][i][Acronym]);

                    format(
                        rankList,
                        sizeof rankList,
                        "%s%s\n",
                        rankList,
                        ClanManagementRanks[playerid][i][Name]
                    );
                }

                if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, "Selecciona un nuevo rango", rankList, "Aceptar", "Cancelar", listitem, inputtext))
                    continue;
                if (!IsPlayerConnected(playerid))
                    return 1;

                new memberDbId = SelectedClanMember[playerid];
                new pid = GetPlayerIdByDBId(memberDbId);

                mysql_format(
                    Connection,
                    szQuery,
                    sizeof szQuery,
                    "UPDATE users SET clan_rank = %d WHERE id = %d",
                    ClanManagementRanks[playerid][listitem][ID],
                    memberDbId
                );

                printf("[SET RANK] %d Acronym='%s'",
                       pid,
                       PlayerRank[pid][Acronym]
                      );

                mysql_tquery(Connection, szQuery);

                if (pid != INVALID_PLAYER_ID)
                {
                    PlayerClan[pid][ClanRank] = ClanManagementRanks[playerid][listitem][ID];

                    PlayerRank[pid][ID]    = ClanManagementRanks[playerid][listitem][ID];
                    PlayerRank[pid][Level] = ClanManagementRanks[playerid][listitem][Level];

                    strcopy(PlayerRank[pid][Name], ClanManagementRanks[playerid][listitem][Name]);
                    strcopy(PlayerRank[pid][Acronym], ClanManagementRanks[playerid][listitem][Acronym]);

                    GetPlayerName(playerid, szName, sizeof(szName));
                    format(
                        szString,
                        sizeof szString,
                        "%s ha cambiado tu rango a %s",
                        szName,
                        PlayerRank[pid][Name]
                    );
                    SendClientMessage(pid, -1, szString);

                    RefreshNametagFor(pid);
                    ClanSkins_LoadForPlayer(pid);
                }

                SendClientMessage(playerid, -1, "Rango actualizado.");
                return 1;
            }
            case 1:
            {
                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "SELECT id, name, type, acronym FROM clan_subdivisions WHERE clan_id = %d",
                             PlayerClan[playerid][ClanID]);
                yield 1;
                await mysql_aquery(Connection, szQuery);
                if (!IsPlayerConnected(playerid))
                    return 1;

                rows = cache_num_rows();
                if (!rows) return SendClientMessage(playerid, -1, "No hay subdivisiones disponibles.");

                new subList[512] = "Sin subdivision\n";
                for (new i = 0; i < rows; i++)
                {
                    cache_get_value_name(i, "name", ClanManagementSubdivisions[playerid][i][Name]);
                    cache_get_value_name_int(i, "id", ClanManagementSubdivisions[playerid][i][ID]);
                    cache_get_value_name_int(i, "type", ClanManagementSubdivisions[playerid][i][Type]);
                    cache_get_value_name(i, "acronym", ClanManagementSubdivisions[playerid][i][Acronym]);
                    format(subList, sizeof(subList), "%s%s\n", subList, ClanManagementSubdivisions[playerid][i][Name]);
                }

                if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, "Selecciona una subdivision", subList, "Aceptar", "Cancelar", listitem, inputtext))
                    continue;
                if (!IsPlayerConnected(playerid))
                    return 1;

                if (listitem == 0)
                {
                    mysql_format(Connection, szQuery, sizeof(szQuery),
                                 "UPDATE users SET subdivision_id = 0 WHERE id = %d",
                                 SelectedClanMember[playerid]);
                    mysql_tquery(Connection, szQuery);

                    foreach (new pid : Player)
                    {
                        if (Player[pid][ID] == SelectedClanMember[playerid])
                        {
                            Player[pid][SubdivisionID] = 0;
                            PlayerSubdivision[pid][ID] = 0;
                            PlayerSubdivision[pid][Type] = 0;
                            PlayerSubdivision[pid][Acronym][0] = EOS;

                            SendClientMessage(pid, -1, "Tu subdivision fue removida.");
                            ClanSkins_LoadForPlayer(pid);
                            break;
                        }
                    }

                    SendClientMessage(playerid, -1, "Subdivision removida.");
                    return 1;
                }

                new idx = listitem - 1;
                new id = ClanManagementSubdivisions[playerid][idx][ID];

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "UPDATE users SET subdivision_id = %d WHERE id = %d",
                             id, SelectedClanMember[playerid]);
                mysql_tquery(Connection, szQuery);

                foreach (new pid : Player)
                {
                    if (Player[pid][ID] == SelectedClanMember[playerid])
                    {
                        Player[pid][SubdivisionID] = id;
                        PlayerSubdivision[pid][ID] = ClanManagementSubdivisions[playerid][idx][ID];
                        PlayerSubdivision[pid][Type] = ClanManagementSubdivisions[playerid][idx][Type];
                        PlayerSubdivision[pid][Acronym] = ClanManagementSubdivisions[playerid][idx][Acronym];

                        GetPlayerName(playerid, szName, sizeof(szName));
                        format(szString, sizeof(szString),
                               "%s ha cambiado tu subdivision a %s, type: %d",
                               szName,
                               ClanManagementSubdivisions[playerid][idx][Name],
                               ClanManagementSubdivisions[playerid][idx][Type]);
                        SendClientMessage(pid, -1, szString);
                        ClanSkins_LoadForPlayer(pid);
                        break;
                    }
                }

                SendClientMessage(playerid, -1, "Subdivision actualizada.");
                return 1;
            }
            case 2:
            {
                new dbId = SelectedClanMember[playerid];
                SetPVarInt(playerid, "nick_dbid", dbId);
                if (!AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Colocar apodo", "Coloca el nuevo apodo del miembro, ejemplo: John Doe. Maximo 24 caracteres. \n{FF0000}El mal uso de apodos puede resultar en un castigo. ", "Aceptar", "Cancelar", listitem, inputtext))
                    continue;
                if (!IsPlayerConnected(playerid))
                    return 1;

                dbId = GetPVarInt(playerid, "nick_dbid");
                new pid = GetPlayerIdByDBId(dbId);

                mysql_format(Connection, szQuery, sizeof szQuery,
                             "UPDATE users SET clan_nickname = '%e' WHERE id = %d",
                             inputtext, dbId);
                mysql_tquery(Connection, szQuery);

                if (pid != INVALID_PLAYER_ID)
                {
                    strcopy(PlayerClan[pid][ClanNickname], inputtext, MAX_PLAYER_NAME);
                    RefreshNametagFor(pid);
                    SendClientMessage(pid, -1, "Tu apodo del clan fue actualizado.");
                }

                SendClientMessage(playerid, -1, "Apodo actualizado correctamente.");

                DeletePVar(playerid, "nick_dbid");
                return 1;
            }
            case 3:
            {
                new const dbId      = SelectedClanMember[playerid];
                new       memberPid = GetPlayerIdByDBId(dbId);

                mysql_format(Connection, szQuery, sizeof(szQuery),
                             "UPDATE users SET clan_leader = 1 WHERE id = %d", dbId);
                mysql_tquery(Connection, szQuery);

                if (memberPid != INVALID_PLAYER_ID)
                {
                    SendClientMessage(memberPid, 0x33CC33FF, "Has sido ascendido a lider del clan!");
                    PlayerClan[memberPid][ClanLeader] = 1;
                }
                SendClientMessage(playerid, 0x33CC33FF, "Has ascendido al jugador a lider del clan.");
                return 1;
            }
            case 4:
            {
                new const dbId = SelectedClanMember[playerid];

                if (dbId == Player[playerid][ID])
                    return SendClientMessage(playerid, -1,
                                             "No puedes expulsarte a vos mismo. Contacta un administrador.");

                mysql_format(Connection, szQuery, sizeof szQuery,
                             "UPDATE users \
SET clan_id = 0, clan_rank = 0, clan_leader = 0, subdivision_id = NULL \
WHERE id = %d",
                             dbId);
                mysql_tquery(Connection, szQuery);

                new memberPid = GetPlayerIdByDBId(dbId);
                if (memberPid != INVALID_PLAYER_ID)
                {
                    PlayerClan[memberPid][ClanID]        = 0;
                    PlayerClan[memberPid][ClanRank]      = 0;
                    Player[memberPid][SubdivisionID] = 0;
                    PlayerClan[memberPid][ClanLeader]    = 0;
                    PlayerClan[memberPid][ClanTag][0]    = '\0';
                    PlayerClan[memberPid][ClanColor]     = 0;
                    Player[memberPid][Comp]          = 0;
                    PlayerRank[memberPid][ID]    = 0;
                    PlayerRank[memberPid][Level] = 0;
                    PlayerRank[memberPid][Name] = '\0';
                    PlayerRank[memberPid][Acronym] = '\0';
                    PlayerClan[memberPid][ClanSkin] = 0;
                    PlayerSubdivision[memberPid][ID] = 0;
                    ClanSkins_LoadForPlayer(memberPid);

                    new activeBoundaryID = GetActiveBoundaryID();
                    new Float:spawnX, Float:spawnY, Float:spawnZ, Float:spawnAngle;
                    GetNoClanSpawnForBoundary(activeBoundaryID, spawnX, spawnY, spawnZ, spawnAngle);
                    SetSpawnInfo(memberPid, 0, Player[memberPid][Skin], spawnX, spawnY, spawnZ, spawnAngle);
                    SpawnPlayer(memberPid);
                    UpdatePlayerMarkers(memberPid);

                    SendClientMessage(memberPid, -1,
                                      "Has sido expulsado del clan por un lider.");
                }

                SendClientMessage(playerid, -1, "Miembro expulsado del clan.");
                return 1;
            }
        }
    }
}

stock GetPlayerIdByDBId(const dbId)
{
    foreach (new pid : Player)
    {
        if (Player[pid][ID] == dbId)
            return pid;
    }
    return INVALID_PLAYER_ID;
}
