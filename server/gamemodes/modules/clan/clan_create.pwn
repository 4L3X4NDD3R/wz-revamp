enum E_TEMPORAL_CLAN {
    ClanName[32],
    ClanTag[10],
    ClanColor[12],
    Skin,
    Float:SpawnX,
    Float:SpawnY,
    Float:SpawnZ,
    Float:SpawnAngle
};

new TempClan[MAX_PLAYERS][E_TEMPORAL_CLAN];

hook OnPlayerConnect(playerid)
{
    ResetClanVariables(playerid);
    return 1;
}

enum SubdivisionType
{
    SUBDIVISION_TYPE_ARMOUR,
    SUBDIVISION_TYPE_AIR,
}

CMD:crearclan(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3) return SendWZMessage(playerid, COLOR_CRIMSON, "Solo los administradores pueden crear clanes.");
    ResetClanVariables(playerid);

    ShowClanCreationTab(playerid);
    return 1;
}

stock ShowClanCreationTab(playerid)
{
    new str[512];
    new listitem;
    new inputtext[128];
    new bool:ok;
    new nameValue[32], tagValue[10], colorValue[10];
    new nameText[64], tagText[32], colorText[32];

    for (;;)
    {
        strunpack(nameValue, TempClan[playerid][ClanName]);
        strunpack(tagValue, TempClan[playerid][ClanTag]);
        strunpack(colorValue, TempClan[playerid][ClanColor]);

        format(nameText, sizeof(nameText), "%s", strlen(nameValue) ? nameValue : "{AAAAAA}(sin definir)");
        format(tagText, sizeof(tagText), "%s", strlen(tagValue) ? tagValue : "{AAAAAA}(sin definir)");
        format(colorText, sizeof(colorText), "%s", strlen(colorValue) ? colorValue : "{AAAAAA}(sin definir)");

        format(str, sizeof(str),
               "Nombre\t%s\nTag\t%s\nColor\t%s\nSkin Base\t%d\nSpawn X\t%.2f\nSpawn Y\t%.2f\nSpawn Z\t%.2f\nAngulo\t%.2f\nSiguiente",
               nameText,
               tagText,
               colorText,
               TempClan[playerid][Skin],
               TempClan[playerid][SpawnX],
               TempClan[playerid][SpawnY],
               TempClan[playerid][SpawnZ],
               TempClan[playerid][SpawnAngle]
              );

        if (!AwaitDialog(playerid, DIALOG_STYLE_TABLIST,
                "Crear Clan - Configura los datos",
                str,
                "Editar", "Cancelar",
                listitem, inputtext))
            return 1;
        if (!IsPlayerConnected(playerid))
            return 1;

        if (listitem < 0 || listitem > 8)
            continue;

        switch (listitem)
        {
            case 0:
            {
                ok = AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Nombre del Clan", "Escribi el nombre de tu clan:", "Aceptar", "Cancelar", listitem, inputtext);
                if (!IsPlayerConnected(playerid))
                    return 1;
                if (ok)
                    format(TempClan[playerid][ClanName], 32, "%s", inputtext);
            }
            case 1:
            {
                ok = AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Tag del Clan", "Escribi el tag (ej: [BAF]):", "Aceptar", "Cancelar", listitem, inputtext);
                if (!IsPlayerConnected(playerid))
                    return 1;
                if (ok)
                    format(TempClan[playerid][ClanTag], 10, "%s", inputtext);
            }
            case 2:
            {
                ok = AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Color del Clan", "Ingresa el color HEX (ej: 0x006400FF):", "Aceptar", "Cancelar", listitem, inputtext);
                if (!IsPlayerConnected(playerid))
                    return 1;
                if (ok)
                {
                    if (!IsValidHexColor(inputtext))
                        SendClientMessage(playerid, -1, "{FF0000}Color invalido. Debe tener formato HEX: 0xXXXXXXFF");
                    else
                        format(TempClan[playerid][ClanColor], 12, "%s", inputtext);
                }
            }
            case 3:
            {
                ok = AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Skin Base", "Escribi el ID de skin (numero):", "Aceptar", "Cancelar", listitem, inputtext);
                if (!IsPlayerConnected(playerid))
                    return 1;
                if (ok)
                    TempClan[playerid][Skin] = strval(inputtext);
            }
            case 4:
            {
                ok = AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Spawn X", "Coordenada X de respawn:", "Aceptar", "Cancelar", listitem, inputtext);
                if (!IsPlayerConnected(playerid))
                    return 1;
                if (ok)
                    TempClan[playerid][SpawnX] = floatstr(inputtext);
            }
            case 5:
            {
                ok = AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Spawn Y", "Coordenada Y de respawn:", "Aceptar", "Cancelar", listitem, inputtext);
                if (!IsPlayerConnected(playerid))
                    return 1;
                if (ok)
                    TempClan[playerid][SpawnY] = floatstr(inputtext);
            }
            case 6:
            {
                ok = AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Spawn Z", "Coordenada Z de respawn:", "Aceptar", "Cancelar", listitem, inputtext);
                if (!IsPlayerConnected(playerid))
                    return 1;
                if (ok)
                    TempClan[playerid][SpawnZ] = floatstr(inputtext);
            }
            case 7:
            {
                ok = AwaitDialog(playerid, DIALOG_STYLE_INPUT, "Angulo de Spawn", "Angulo de respawn (0-360):", "Aceptar", "Cancelar", listitem, inputtext);
                if (!IsPlayerConnected(playerid))
                    return 1;
                if (ok)
                    TempClan[playerid][SpawnAngle] = floatstr(inputtext);
            }
            case 8:
            {
                if (!AwaitDialog(playerid, DIALOG_STYLE_MSGBOX, "Confirmar creacion de clan", "Estas seguro que queres crear este clan con los datos actuales?", "Crear", "Cancelar", listitem, inputtext))
                {
                    if (!IsPlayerConnected(playerid))
                        return 1;
                    continue;
                }
                if (!IsPlayerConnected(playerid))
                    return 1;

                new name[32], tag[10], color[12];
                strunpack(name, TempClan[playerid][ClanName]);
                strunpack(tag, TempClan[playerid][ClanTag]);
                strunpack(color, TempClan[playerid][ClanColor]);

                printf("CLAN COLOR: %s", TempClan[playerid][ClanColor]);

                format(szQuery, sizeof(szQuery),
                       "INSERT INTO clans (name, tag, color, skin, spawn_x, spawn_y, spawn_z, spawn_angle) VALUES ('%s', '%s', '%s', %d, %.2f, %.2f, %.2f, %.2f)",
                       name, tag, color,
                       TempClan[playerid][Skin],
                       TempClan[playerid][SpawnX],
                       TempClan[playerid][SpawnY],
                       TempClan[playerid][SpawnZ],
                       TempClan[playerid][SpawnAngle]
                      );

                printf("[DEBUG] QUERY CREAR CLAN: %s", szQuery);

                yield 1;
                await mysql_aquery(Connection, szQuery);
                if (!IsPlayerConnected(playerid))
                    return 1;

                new clanid = cache_insert_id();

                PlayerClan[playerid][ClanID] = clanid;
                PlayerClan[playerid][ClanRank] = 1;

                GetAccountName(playerid, szName, sizeof(szName));
                format(szQuery, sizeof(szQuery),
                       "UPDATE users SET clan_id = %d, clan_rank = 1, clan_leader = %d, clan_nickname = '%e' WHERE name = '%e'",
                       clanid, true, szName, szName);

                mysql_tquery(Connection, szQuery);

                SendClientMessage(playerid, -1, "{00FF00}[CLAN] Clan creado con exito! Sos el lider.");

                PlayerClan[playerid][ClanTag] = TempClan[playerid][ClanTag];
                PlayerClan[playerid][ClanColor] = HexToInt(TempClan[playerid][ClanColor]);
                PlayerClan[playerid][ClanTag] = TempClan[playerid][ClanTag];
                PlayerClan[playerid][ClanSpawnX] = TempClan[playerid][SpawnX];
                PlayerClan[playerid][ClanSpawnY] = TempClan[playerid][SpawnY];
                PlayerClan[playerid][ClanSpawnZ] = TempClan[playerid][SpawnZ];
                format(PlayerClan[playerid][ClanNickname], MAX_PLAYER_NAME, "%s", szName);
                PlayerClan[playerid][ClanLeader] = 1;
                PlayerClan[playerid][ClanSkin] = TempClan[playerid][Skin];
                ClanSkins_ApplyClanDefault(playerid);
                ClanSkins_LoadForPlayer(playerid);

                SetSpawnInfo(playerid, 0, Player[playerid][Skin], TempClan[playerid][SpawnX], TempClan[playerid][SpawnY], TempClan[playerid][SpawnZ], TempClan[playerid][SpawnAngle]);
                SetPlayerColor(playerid, HexToInt(TempClan[playerid][ClanColor]));
                SpawnPlayer(playerid);
                UpdatePlayerMarkers(playerid);
                return 1;
            }
        }
    }
}

CMD:miclan(playerid, params[])
{
    format(szString, sizeof(szString),
           "Tu clan: %s (ID: %d)",
           PlayerClan[playerid][ClanName],
           PlayerClan[playerid][ClanID]);
    SendWZMessage(playerid, COLOR_GREEN, szString);
    return 1;
}


stock ResetClanVariables(playerid)
{
    TempClan[playerid][ClanName][0] = '\0';
    TempClan[playerid][ClanTag][0] = '\0';
    TempClan[playerid][ClanColor][0] = '\0';
    TempClan[playerid][Skin] = 0;
    TempClan[playerid][SpawnX] = 0.0;
    TempClan[playerid][SpawnY] = 0.0;
    TempClan[playerid][SpawnZ] = 0.0;
    TempClan[playerid][SpawnAngle] = 0.0;

    return 1;
}
