new szString[256];
new szString2[256];
new szQuery[512];
new szName[MAX_PLAYER_NAME];
new szName2[MAX_PLAYER_NAME];
new OnlinePlayers = 0;
new bool:SpecialtiesEnabled;

// Loopback or RFC1918 private LAN (for local/dev launcher-auth and CEF shortcuts).
stock bool:IsPlayerLocalNetwork(playerid)
{
    if (!IsPlayerConnected(playerid))
        return false;

    new ip[46];
    GetPlayerIp(playerid, ip, sizeof ip);

    if (!strcmp(ip, "127.0.0.1", true)
        || !strcmp(ip, "::1", true)
        || !strcmp(ip, "0:0:0:0:0:0:0:1", true))
        return true;

    // 127.0.0.0/8
    if (!strcmp(ip, "127.", true, 4))
        return true;

    // 10.0.0.0/8
    if (!strcmp(ip, "10.", true, 3))
        return true;

    // 192.168.0.0/16
    if (!strcmp(ip, "192.168.", true, 8))
        return true;

    // 172.16.0.0/12
    if (!strcmp(ip, "172.", true, 4))
    {
        new octet[4], i = 4, j = 0;
        while (ip[i] != EOS && ip[i] != '.' && j < 3)
        {
            octet[j++] = ip[i++];
        }
        octet[j] = EOS;

        new second = strval(octet);
        if (second >= 16 && second <= 31)
            return true;
    }

    return false;
}

new const CompanyColors[][] =
{
    "{FF0000}", "{000080}", "{FFA500}", "{FFFF00}", "{D3D3D3}", "{800000}", "{228B22}", "{F5F5DC}", "{40E0D0}", "{FFC0CB}",
    "{556B2F}", "{BFFF00}", "{000000}", "{8B4513}", "{FF4500}", "{FFD700}", "{4169E1}", "{DC143C}", "{C0C0C0}", "{E2725B}",
    "{00008B}", "{808000}", "{FFBF00}", "{FFFFFF}", "{FFDB58}", "{0A0A0A}"
};

/* Aircraft role for spawn/drive and bomb permission gating */
enum E_AIRCRAFT_ROLE
{
    AIRCRAFT_ROLE_NONE,
    AIRCRAFT_ROLE_TRANSPORT,
    AIRCRAFT_ROLE_SUPPORT,
    AIRCRAFT_ROLE_UAV,
    AIRCRAFT_ROLE_CAS,
    AIRCRAFT_ROLE_BOMBER
};

stock IsAircraft(modelid)
{
    switch (modelid)
    {
        // Planes
        case 460, 476, 511, 512, 513, 519, 520, 553, 577, 592, 593:
            return 1;
        // Helicopters
        case 417, 425, 447, 469, 487, 488, 497, 548, 563:
            return 1;
    }
    return 0;
}

/* Returns aircraft role by model; AIRCRAFT_ROLE_NONE if not in role list or not aircraft */
stock E_AIRCRAFT_ROLE:GetAircraftRole(modelid)
{
    switch (modelid)
    {
        case 487, 563, 488, 511, 417, 497:
            return AIRCRAFT_ROLE_TRANSPORT;  /* Maverick, Raindance, SATV, Beagle, Leviathan, Police Maverick */
        case 519:
            return AIRCRAFT_ROLE_SUPPORT;    /* Shamal */
        case 593:
            return AIRCRAFT_ROLE_UAV;        /* Dodo */
        case 425, 520, 447:
            return AIRCRAFT_ROLE_CAS;        /* Hunter, Hydra, SeaSparrow */
        case 476, 553:
            return AIRCRAFT_ROLE_BOMBER;     /* Rustler, Nevada */
        case 592:
            return AIRCRAFT_ROLE_TRANSPORT;  /* Andromada - supply drop aircraft */
    }
    return AIRCRAFT_ROLE_NONE;
}

stock IsHeavyVehicle(modelid)
{
    switch (modelid)
    {
        case 432, 407, 416, 420, 427, 437, 438, 490:
            return 1; // Camiones y vehiculos pesados
    }
    return 0; // No es un vehiculo pesado
}

stock CleanChat(playerid)
{
    for (new i = 0; i < 100; i++)
    {
        SendClientMessage(playerid, -1, "");
    }
}

stock CountPlayers()
{
    new count = 0;
    for (new i = 0; i < MAX_PLAYERS; i++)
    {
        if (IsConnected(i))
        {
            count++;
        }
    }
    return count;
}

stock IsConnected(playerid)
{
    if (playerid < 0 || playerid > MAX_PLAYERS)
    {
        return false;
    }
    if (IsPlayerConnected(playerid))
    {
        // if(Player[playerid][Logged] == true) {
        //     return true;
        // }
        return false;
    }
    return false;
}

forward KickPlayer(playerid);
public KickPlayer(playerid)
{
    Kick(playerid);
}

stock HexToInt(const str[])
{
    new idx = 0, res = 0, digit;

    // omite 0x / 0X / # si existe
    if (str[0] == '0' && (str[1] == 'x' || str[1] == 'X')) idx = 2;
    else if (str[0] == '#') idx = 1;

    for (; str[idx] != '\0'; idx++)
    {
        digit = str[idx];

        if (digit >= '0' && digit <= '9')
            digit -= '0';
        else if (digit >= 'A' && digit <= 'F')
            digit = digit - 'A' + 10;
        else if (digit >= 'a' && digit <= 'f')
            digit = digit - 'a' + 10;
        else           // caracter no valido -> salta o corta aqui
            continue;

        res = (res << 4) | digit;   // equivale a res*16 + digit, pero mas rapido
    }
    return res;
}

new const AnimLibs[][] =
{
    "AIRPORT",      "ATTRACTORS",   "BAR",          "BASEBALL",     "BD_FIRE",
    "BEACH",        "BENCHPRESS",   "BF_INJECTION", "BIKE_DBZ",     "BIKED",
    "BIKEH",        "BIKELEAP",     "BIKES",        "BIKEV",        "BLOWJOBZ",
    "BMX",          "BOMBER",       "BOX",          "BSKTBALL",     "BUDDY",
    "BUS",          "CAMERA",       "CAR",          "CAR_CHAT",     "CARRY",
    "CASINO",       "CHAINSAW",     "CHOPPA",       "CLOTHES",      "COACH",
    "COLT45",       "COP_AMBIENT",  "COP_DVBYZ",    "CRACK",        "CRIB",
    "DAM_JUMP",     "DANCING",      "DEALER",       "DILDO",        "DODGE",
    "DOZER",        "DRIVEBYS",     "FAT",          "FIGHT_B",      "FIGHT_C",
    "FIGHT_D",      "FIGHT_E",      "FINALE",       "FINALE2",      "FLAME",
    "FLOWERS",      "FOOD",         "FREEWEIGHTS",  "GANGS",        "GFUNK",
    "GHANDS",       "GHETTO_DB",    "GOGGLES",      "GRAFFITI",     "GRAVEYARD",
    "GRENADE",      "GYMNASIUM",    "HAIRCUTS",     "HEIST9",       "INT_HOUSE",
    "INT_OFFICE",   "INT_SHOP",     "JST_BUISNESS", "KART",         "KISSING",
    "KNIFE",        "LAPDAN1",      "LAPDAN2",      "LAPDAN3",      "LOWRIDER",
    "MD_CHASE",     "MD_END",       "MEDIC",        "MISC",         "MTB",
    "MUSCULAR",     "NEVADA",       "ON_LOOKERS",   "OTB",          "PARACHUTE",
    "PARK",         "PAULNMAC",     "PED",          "PLAYER_DVBYS", "PLAYIDLES",
    "POLICE",       "POOL",         "POOR",         "PYTHON",       "QUAD",
    "QUAD_DBZ",     "RAPPING",      "RIFLE",        "RIOT",         "ROB_BANK",
    "ROCKET",       "RUNNINGMAN",   "RUSTLER",      "RYDER",        "SCRATCHING",
    "SEX",          "SHAMAL",       "SHOP",         "SHOTGUN",      "SILENCED",
    "SKATE",        "SMOKING",      "SNIPER",       "SNM",          "SPRAYCAN",
    "STRIP",        "SUNBATHE",     "SWAT",         "SWEET",        "SWIM",
    "SWORD",        "TANK",         "TATTOOS",      "TEC",          "TRAIN",
    "TRUCK",        "UZI",          "VAN",          "VENDING",      "VORTEX",
    "WAYFARER",     "WEAPONS",      "WOP",          "WUZI"
};

stock PreloadAnimLibs(playerid)
{
    for (new i = 0; i < sizeof(AnimLibs); i++)
    {
        ApplyAnimation(playerid, AnimLibs[i], "null", 4.0, 0, 0, 0, 0, 0, SYNC_NONE);
    }
    return 1;
}

stock IsPlayerAiming(playerid)
{
    new anim = GetPlayerAnimationIndex(playerid);
    if (((anim >= 1160) && (anim <= 1163)) || (anim == 1167) || (anim == 1365) ||
            (anim == 1643) || (anim == 1453) || (anim == 220)) return 1;
    return 0;
}

stock bool:AwaitDialog(playerid, DIALOG_STYLE:style, const caption[], const info[], const button1[], const button2[], &listitem, inputtext[], len = sizeof inputtext)
{
    yield 1;
    new responses[E_ASYNC_DIALOG];
    await_arr(responses) ShowPlayerAsyncDialog(playerid, style, caption, info, button1, button2);
    listitem = responses[E_ASYNC_DIALOG_LISTITEM];
    inputtext[0] = EOS;
    strcat(inputtext, responses[E_ASYNC_DIALOG_INPUTTEXT], len);
    return bool:responses[E_ASYNC_DIALOG_RESPONSE];
}