#include <pp-hooks>

CMD:g(playerid, params[])
{
    if (isnull(params)) return SendClientMessage(playerid, -1, "Uso: /g [mensaje global]");


    GetPlayerDisplayName(playerid, szName, sizeof(szName));


    new vipTag[8] = "";
    if (Player[playerid][VIPLevel] >= 1)
    {
        format(vipTag, sizeof vipTag, "[VIP] ");
    }

    if (Player[playerid][ClanID] > 0)
    {
        if (PlayerRank[playerid][Acronym])
        {
            format(szString, sizeof(szString), "[G] %s%s %s %s:{EEEEEE} %s", vipTag, PlayerClan[playerid][ClanTag], PlayerRank[playerid][Acronym], szName, params);
        }
        else
        {
            format(szString, sizeof(szString), "[G] %s%s %s:{EEEEEE} %s", vipTag, PlayerClan[playerid][ClanTag], szName, params);
        }
    }
    else
    {
        format(szString, sizeof(szString), "[G] %s%s:{EEEEEE} %s", vipTag, szName, params);
    }

    foreach (new i:Player)
    {
        if (!IsPlayerConnected(i)) continue;

        // Enviar solo a jugadores que no tengan los mensajes globales desactivados
        if (Player[i][NoGlobal] == false)
        {
            // VIP gets exotic magenta color, others get normal blue
            new color = (Player[playerid][VIPLevel] >= 1) ? 0xFF1493FF : 0x0052EBFF;
            SendClientMessage(i, color, szString);
        }
    }

    return 1;
}

// Called from WzChat_ProcessText (chat_cef.pwn): local / clan chat.
stock Comms_OnText(playerid, text[])
{
    // Let other hooks handle $ and ! - don't process chat local for these
    if (text[0] == '$' || text[0] == '!') return 1;

    new compColor[10];
    GetPlayerDisplayName(playerid, szName, sizeof(szName));

    // Obtener color embebido de la compania
    new compId = Player[playerid][Comp];
    if (compId >= 1 && compId <= 26)
        format(compColor, sizeof(compColor), "%s", CompanyColors[compId - 1]);
    else
        compColor = "{FFFFFF}";

    // Armar mensaje: [R] se pintara por color del clan al enviarlo

    new vipTag[8] = "";
    if (Player[playerid][VIPLevel] >= 1)
    {
        format(vipTag, sizeof vipTag, "[VIP] ");
    }

    // if not in a clan he shouldnot have a acronym
    if (Player[playerid][ClanID] > 0)
    {
        if (PlayerRank[playerid][Acronym][0] == '\0')
        {
            format(szString, sizeof(szString),
                   "[R] %s%s%s:{EEEEEE} %s",
                   compColor, vipTag, szName, text
                  );
        }
        else
        {
            format(szString, sizeof(szString),
                   "[R] %s%s%s %s:{EEEEEE} %s",
                   compColor, vipTag, PlayerRank[playerid][Acronym], szName, text
                  );
        }
    }
    else
    {
        format(szString, sizeof(szString), "[R] %s%s%s:{EEEEEE} %s", compColor, vipTag, szName, text);
    }

    foreach (new i : Player)
    {
        if (!IsPlayerConnected(i)) continue;

        // Enviar solo a miembros del mismo clan
        if (PlayerClan[playerid][ClanID] > 0)
        {
            if (strcmp(PlayerClan[i][ClanID], PlayerClan[playerid][ClanID], true) == 0)
            {
                SendClientMessage(i, PlayerClan[playerid][ClanColor], szString);
            }
        }
        // O a civiles entre si
        else if (PlayerClan[i][ClanID] == 0)
        {
            SendClientMessage(i, 0xFFFFFFFF, szString); // Blanco para civiles
        }
    }

    return 0;
}

CMD:pm(playerid, params[])
{
    new targetid, text[128];

    if (sscanf(params, "us[128]", targetid, text))
        return SendClientMessage(playerid, COLOR_ERROR,
                                 "Uso: /pm <ID jugador> <mensaje>");

    if (targetid == playerid)
        return SendClientMessage(playerid, COLOR_ERROR,
                                 "¡No puedes enviarte un PM a ti mismo!");

    if (!IsPlayerConnected(targetid))
        return SendClientMessage(playerid, COLOR_ERROR,
                                 "Ese jugador no esta conectado.");

    if (Player[targetid][NoPM] == true)
        return SendClientMessage(playerid, COLOR_ERROR,
                                 "Ese jugador ha desactivado los mensajes privados.");

    GetPlayerDisplayName(playerid, szName, sizeof(szName));
    GetPlayerDisplayName(targetid, szName2, sizeof(szName2));

    format(szString, sizeof szString, "[PM] %s (%d): %s", szName, playerid, text);
    SendClientMessage(targetid, COLOR_PM, szString);

    format(szString, sizeof szString, "[PM] %s (%d): %s", szName2, targetid, text);
    SendClientMessage(playerid, COLOR_PM_ECHO, szString);

    return 1;
}

CMD:nopm(playerid, params[])
{
    if (Player[playerid][NoPM] == false)
    {
        Player[playerid][NoPM] = true;
        SendWZMessage(playerid, COLOR_CRIMSON, "Has desactivado los mensajes privados.");
    }
    else
    {
        Player[playerid][NoPM] = false;
        SendWZMessage(playerid, COLOR_GREEN, "Has activado los mensajes privados.");
    }
    return 1;
}

CMD:nog(playerid, params[])
{
    if (Player[playerid][NoGlobal] == false)
    {
        Player[playerid][NoGlobal] = true;
        SendWZMessage(playerid, COLOR_CRIMSON, "Has desactivado los mensajes globales.");
    }
    else
    {
        Player[playerid][NoGlobal] = false;
        SendWZMessage(playerid, COLOR_GREEN, "Has activado los mensajes globales.");
    }
    return 1;
}

stock GetPlayerDisplayName(playerid, name[], size)
{
    // Si tiene nickname del clan, usarlo
    if (!isnull(PlayerClan[playerid][ClanNickname]))
    {
        format(name, size, "%s", PlayerClan[playerid][ClanNickname]);
    }
    else
    {
        GetPlayerName(playerid, name, size);
    }

    return 1;
}