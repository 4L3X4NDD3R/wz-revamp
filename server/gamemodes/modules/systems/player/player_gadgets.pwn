#include <pp-hooks>

stock ApplySkinChange(playerid, skinid)
{
    SetPlayerSkin(playerid, skinid);

    if (!RandomMode[playerid])
    {
        Player[playerid][Skin] = skinid;
    }

    new team, skin, Float:spawnX, Float:spawnY, Float:spawnZ, Float:angle;
    new WEAPON:weapon1, ammo1, WEAPON:weapon2, ammo2, WEAPON:weapon3, ammo3;

    GetSpawnInfo(playerid, team, skin,
                 spawnX, spawnY, spawnZ, angle,
                 weapon1, ammo1, weapon2, ammo2, weapon3, ammo3);

    SetSpawnInfo(playerid, team, skinid,
                 spawnX, spawnY, spawnZ, angle,
                 weapon1, ammo1, weapon2, ammo2, weapon3, ammo3);

    format(szString, sizeof szString,
           "Te has cambiado a la skin %d.", skinid);
    SendWZMessage(playerid, COLOR_GREEN, szString);

    PlayerPlaySound(playerid, 20803, 0.0, 0.0, 0.0);
}

CMD:skin(playerid, params[])
{
    new skinid;

    if (sscanf(params, "d", skinid))
        return SendWZMessage(playerid, COLOR_CRIMSON, "USO: /skin [ID]");

    if (skinid < 1 || skinid > 310)
        return SendWZMessage(playerid, COLOR_CRIMSON,
                             "Debes escoger una skin entre 1 y 310.");

    if (!RandomMode[playerid] && PlayerClan[playerid][ClanID] > 0)
    {
        if (Player[playerid][VIPLevel] >= 1)
        {
            new baseSkin = PlayerClan[playerid][ClanSkin];
            if (baseSkin > 0 && skinid >= baseSkin - 5 && skinid <= baseSkin + 5)
            {
                ApplySkinChange(playerid, skinid);
                return 1;
            }

            if (IsSkinReservedByOtherClan(playerid, skinid))
            {
                return SendWZMessage(playerid, COLOR_CRIMSON,
                                     "No puedes usar esta skin, esta reservada por otro clan.");
            }
        }
        else
        {
            if (!IsSkinAllowedForClan(playerid, skinid))
            {
                new base = PlayerClan[playerid][ClanSkin];
                format(szString, sizeof szString,
                       "Solo puedes usar skins entre %d y %d.",
                       base - 5, base + 5);
                return SendWZMessage(playerid, COLOR_CRIMSON, szString);
            }
        }
    }

    ApplySkinChange(playerid, skinid);
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    // Random mode keeps its temporary /skin only in the spawn info, but a custom
    // model (clan skins, 20001+) given that way reached the client as CJ: the skin
    // has to be set again after spawning, in both modes.
    new skin = Player[playerid][Skin];
    if (RandomMode[playerid])
    {
        new team, spawnSkin, Float:sx, Float:sy, Float:sz, Float:sa;
        new WEAPON:w1, a1, WEAPON:w2, a2, WEAPON:w3, a3;
        GetSpawnInfo(playerid, team, spawnSkin, sx, sy, sz, sa, w1, a1, w2, a2, w3, a3);
        if (spawnSkin > 0)
            skin = spawnSkin;
    }
    if (skin > 0)
        SetPlayerSkin(playerid, skin);
    return 1;
}

CMD:p(playerid, params[])
{
    SendWZMessage(playerid, COLOR_CRIMSON, "Has sacado un paracaidas!");
    GivePlayerWeapon(playerid, WEAPON_PARACHUTE, 1);
}

CMD:bino(playerid, params[])
{
    SendWZMessage(playerid, COLOR_CRIMSON, "Has sacado unos binoculares!");
    GivePlayerWeapon(playerid, WEAPON_CAMERA, 1000);
    return 1;
}

CMD:nocturna(playerid, params[])
{
    SendWZMessage(playerid, COLOR_GREEN, "Has obtenido gafas de vision nocturna!");
    GivePlayerWeapon(playerid, WEAPON_NIGHT_VISION_GOGGLES, 1);
    return 1;
}

CMD:termica(playerid, params[])
{
    SendWZMessage(playerid, COLOR_GREEN, "Has obtenido gafas de vision termica!");
    GivePlayerWeapon(playerid, WEAPON_THERMAL_GOGGLES, 1);
    return 1;
}

CMD:debug(playerid, params[])
{
    if (CallLocalFunction("Story_IsRunning", ""))
        return SendWZMessage(playerid, COLOR_CRIMSON, "No podes usar debug durante el evento.");

    if (PlayerClan[playerid][ClanID] > 0)
    {
        if (!IsPlayerInRangeOfPoint(playerid, 100.0, PlayerClan[playerid][ClanSpawnX], PlayerClan[playerid][ClanSpawnY], PlayerClan[playerid][ClanSpawnZ])) return SendWZMessage(playerid, COLOR_CRIMSON, "Solo puedes debugearte en tu spawn de clan.");
    }
    else
    {
        if (!IsPlayerInRangeOfPoint(playerid, 100.0, 2026.8955, 1007.7667, 10.8203)) return SendWZMessage(playerid, COLOR_CRIMSON, "Solo puedes debugearte en tu spawn.");
    }

    TogglePlayerControllable(playerid, true);
    SpawnPlayer(playerid);

    if (RandomMode[playerid] == true)
    {
        SetPlayerVirtualWorld(playerid, 0);
        SendClientMessage(playerid, COLOR_CRIMSON, "Sacandote del modo random para desbugearte.");
        RandomMode[playerid] = false;
    }

    return 1;
}
