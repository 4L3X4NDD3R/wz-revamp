#include <pp-hooks>

#include <antycheat.inc>
// #include <AC_Black_Diamond.inc>

#define MAX_BLACKLIST 100

new bl_playerid[MAX_BLACKLIST];
new bl_reason[MAX_BLACKLIST][32];
new bl_timestamp[MAX_BLACKLIST][22];
new bl_count;

stock AddToBlacklist(playerid, const reason[])
{
    if (bl_count >= MAX_BLACKLIST)
        return 0;

    new year, month, day, hour, minute, second;
    getdate(year, month, day);
    gettime(hour, minute, second);

    new datetime[22];
    format(datetime, sizeof datetime,
           "%04d-%02d-%02d %02d:%02d:%02d",
           year, month, day, hour, minute, second
          );

    bl_playerid[bl_count] = playerid;
    format(bl_reason[bl_count], 32, "%s", reason);
    format(bl_timestamp[bl_count], 22, "%s", datetime);

    bl_count++;
    return 1;
}

hook OnPlayerConnect(playerid)
{
    if (!IsPlayerUsingOmp(playerid))
    {
        SendClientMessage(playerid, COLOR_CRIMSON, "Para la proxima semana no se podra ingresar sin open.mp, ir descargandolo!");
        // SetTimerEx("KickPlayer", 1500, false, "d", playerid);
    }
    return 1;
}

hook OnPlayerSFDetected(playerid)
{
    // recorrer entradas 0..bl_count
    for (new i = 0; i < bl_count; i++)
    {
        if (bl_playerid[i] == playerid && !strcmp(bl_reason[i], "SAMPFUNCS"))
        {
            printf("%s volvio a detectar SAMPFUNCS", GetPlayerName(bl_playerid[i], szString, sizeof szString));
            return 1;
        }
    }

    AddToBlacklist(playerid, "SAMPFUNCS");
    return 1;
}

hook OnPlayerMVFDetected(playerid)
{
    for (new i = 0; i < bl_count; i++)
    {
        if (bl_playerid[i] == playerid && !strcmp(bl_reason[i], "Asi Loader"))
        {
            printf("%s volvio a detectar Asi Loader", GetPlayerName(bl_playerid[i], szString, sizeof szString));
            return 1;
        }
    }

    AddToBlacklist(playerid, "Asi Loader");
    return 1;
}

hook OnPlayerModsDetected(playerid, cheatID)
{
    // CLEO and MoonLoader are allowed. The launcher ships those scripts.
    #pragma unused playerid
    #pragma unused cheatID
    return 1;
}


hook OnPlayerWHDetected(playerid)
{
    for (new i = 0; i < bl_count; i++)
    {
        if (bl_playerid[i] == playerid && !strcmp(bl_reason[i], "WallHack"))
        {
            printf("%s volvio a detectar WallHack", GetPlayerName(bl_playerid[i], szString, sizeof szString));
            return 1;
        }
    }

    AddToBlacklist(playerid, "WallHack");
    return 1;
}

hook OnPlayerSobeitDetected(playerid, cheatID)
{
    if (cheatID == 1 || cheatID == 11 || cheatID == 18)
    {
        SendClientMessage(playerid, COLOR_CRIMSON, "No esta permitido el uso de Sobeit");
        PlayerPlaySound(playerid, 31202, 0.0, 0.0, 0.0);
        SetTimerEx("KickPlayer", 1500, false, "d", playerid);
    }
    return 1;
}

hook OnPlayerAimDetected(playerid)
{
    for (new i = 0; i < bl_count; i++)
    {
        if (bl_playerid[i] == playerid && !strcmp(bl_reason[i], "Aimbot"))
        {
            printf("%s volvio a detectar Aimbot", GetPlayerName(bl_playerid[i], szString, sizeof szString));
            return 1;
        }
    }

    AddToBlacklist(playerid, "Aimbot");
    return 1;
}

hook OnSprintHookDetected(playerid)
{
    SendClientMessage(playerid, COLOR_CRIMSON, "No esta permitido el uso de SprintHook");
    PlayerPlaySound(playerid, 31202, 0.0, 0.0, 0.0);
    SetTimerEx("KickPlayer", 1500, false, "d", playerid);
    return 1;
}

hook OnBypassDetected(playerid)
{
    SendClientMessage(playerid, COLOR_CRIMSON, "No esta permitido el uso de Bypass");
    PlayerPlaySound(playerid, 31202, 0.0, 0.0, 0.0);
    SetTimerEx("KickPlayer", 1500, false, "d", playerid);
    return 1;
}

hook OnExtraWsDetected(playerid)
{
    SendClientMessage(playerid, COLOR_CRIMSON, "No esta permitido el uso de ExtraWs");
    PlayerPlaySound(playerid, 31202, 0.0, 0.0, 0.0);
    SetTimerEx("KickPlayer", 1500, false, "d", playerid);
    return 1;
}

CMD:blacklist(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 1)
        return SendClientMessage(playerid, COLOR_CRIMSON, "No tienes permiso para usar este comando.");

    new list[1024], name[24];
    list[0] = EOS;

    for (new i = 0; i < bl_count; i++)
    {
        if (!IsPlayerConnected(bl_playerid[i]))
            continue;

        GetPlayerName(bl_playerid[i], name, sizeof name);

        format(list, sizeof list, "%s%s\t%s\t%s\n",
               list,
               name,
               bl_reason[i],
               bl_timestamp[i]
              );
    }

    new listitem, inputtext[128];
    if (!AwaitDialog(playerid, DIALOG_STYLE_LIST, "Blacklist", list, "Cerrar", "", listitem, inputtext))
        return 1;
    return 1;
}