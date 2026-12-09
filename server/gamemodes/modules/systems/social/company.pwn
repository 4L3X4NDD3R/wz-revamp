#include <pp-hooks>

#define SOLID(%0)       ( ((%0) & 0xFFFFFF00) | 0x000000FF )   // alpha FF
// Alpha 0 hides the radar blip. The nametag still draws with this RGB.
#define HIDE(%0)        (  (%0) & 0xFFFFFF00 )
#define UAV_ENEMY_RED            0xFF0000AA
#define UAV_SPAWN_REFRESH_RADIUS 450.0

#define MAX_COMPANIES 26

/* True while this player is actively piloting the Dodo with UAV role.
   Set/cleared only on vehicle state change and death, never on stream callbacks. */
static bool:PlayerInUAV[MAX_PLAYERS];

// Company
CMD:c(playerid, params[])
{
    // only clan members can select company
    if (PlayerClan[playerid][ClanID] == 0)
    {
        SendClientMessage(playerid, -1, "Debes pertenecer a un clan para seleccionar una compania!");
        return 1;
    }
    new const CompanyNames[][] =
    {
        "Alpha", "Bravo", "Charlie", "Delta", "Echo", "Foxtrot", "Golf", "Hotel", "India", "Juliett",
        "Kilo", "Lima", "Mike", "November", "Oscar", "Papa", "Quebec", "Romeo", "Sierra", "Tango",
        "Uniform", "Victor", "Whiskey", "X-ray", "Yankee", "Zulu"
    };

    new dialogStr[2048];
    new maxCompanies = (Player[playerid][VIPLevel] >= 1) ? MAX_COMPANIES : 4;
    
    for (new i = 0; i < maxCompanies; i++)
    {
        strcat(dialogStr, "Compania ");
        strcat(dialogStr, CompanyColors[i]);
        strcat(dialogStr, CompanyNames[i]);

        if (Player[playerid][Comp] == i + 1)
            strcat(dialogStr, " [X]");

        strcat(dialogStr, "\n");
    }

    // "Sin compania"
    strcat(dialogStr, "Sin compania");
    if (Player[playerid][Comp] == 0)
        strcat(dialogStr, " [X]");

    new listitem, inputtext[128];
    if (!AwaitDialog(playerid, DIALOG_STYLE_LIST,
                "Selecciona tu compania",
                dialogStr,
                "Seleccionar", "Salir",
                listitem, inputtext))
        return 1;

    // TODO: PASAR A ENUM
    if (listitem == maxCompanies)
    {
        Player[playerid][Comp] = 0;
        UpdatePlayerMarkers(playerid);
        return 1;
    }

    if (listitem >= maxCompanies)
        return SendClientMessage(playerid, -1, "Solo los VIP pueden seleccionar esta compania.");

    Player[playerid][Comp] = listitem + 1; // Guarda compania (1=Alpha...)
    SendClientMessage(playerid, -1, "Compania asignada, escribe con $ en el chat para hablar con tu compania!");

    CallLocalFunction("UpdateNameTag", "i", playerid);

    UpdatePlayerMarkers(playerid); // Actualiza los marcadores de los jugadores
    return 1;
}

// Called from WzChat_ProcessText (chat_cef.pwn). 0 = handled.
stock Company_OnText(playerid, text[])
{
    if (text[0] == '$')
    {
        foreach (new i:Player)
        {
            if (Player[i][Comp] >= 1 && Player[i][Comp] == Player[playerid][Comp])
            {
                GetPlayerName(i, szName, sizeof(szName));
                format(szString, sizeof(szString), "[COMP] %s:{EEEEEE} %s", szName, text);
                SendClientMessage(i, GetCompanyColor(Player[i][Comp]), szString);
            }
        }
        return 0;
    }
    return 1;
}

// Colour viewer should see on target.
// Same clan: company colour, or the clan base colour when they have no company.
// Other clan: always the clan base colour. No clan: COLOR_NOCLAN.
stock ViewerNametagColor(viewer, target)
{
    if (PlayerClan[target][ClanID] == 0)
        return COLOR_NOCLAN;

    new bool:sameClan = PlayerClan[viewer][ClanID] != 0 &&
        PlayerClan[viewer][ClanID] == PlayerClan[target][ClanID];

    if (sameClan)
    {
        new col = GetCompanyColor(Player[target][Comp]);
        if (col != -1)
            return col;
    }

    return PlayerClan[target][ClanColor];
}

stock UpdatePlayerMarkers(playerid)
{
    /* 1 ? nametag propio */
    SetPlayerColor(
        playerid,
        PlayerClan[playerid][ClanID] != 0
        ? PlayerClan[playerid][ClanColor]
        : COLOR_NOCLAN
    );

    /* 2 ? blip propio (compania, clan o gris) */
    new myCompanyColor = GetCompanyColor(Player[playerid][Comp]);
    new selfColor      = myCompanyColor != -1
                         ? myCompanyColor
                         : (PlayerClan[playerid][ClanID] != 0 ? PlayerClan[playerid][ClanColor] : COLOR_NOCLAN);

    SetPlayerMarkerForPlayer(playerid, playerid, SOLID(selfColor));

    /* UAV: viewer in Dodo sees enemies as red.
       Read the stable state flag; no vehicle re-check here to avoid sync timing issues. */
    new bool:viewerInUAV = PlayerInUAV[playerid];

    /* 3 ? resto de jugadores */
    foreach (new i:Player)
    {
        if (!IsPlayerConnected(i) || i == playerid) continue;

        new bool:sameClan = PlayerClan[playerid][ClanID] != 0 &&
                                              PlayerClan[playerid][ClanID] == PlayerClan[i][ClanID];

        new tagColor = ViewerNametagColor(playerid, i);

        /* Viewer -> target. Same clan: opaque company colour and a visible blip.
           Other clan: nametag in the base colour, radar blip hidden. */
        if (sameClan)
            SetPlayerMarkerForPlayer(playerid, i, SOLID(tagColor));
        else if (viewerInUAV && IsPlayerStreamedIn(i, playerid))
            SetPlayerMarkerForPlayer(playerid, i, SOLID(UAV_ENEMY_RED));
        else
            SetPlayerMarkerForPlayer(playerid, i, HIDE(tagColor));

        new theirView = ViewerNametagColor(i, playerid);

        /* Target -> viewer. Same rule, so a company colour is not shown to other clans. */
        if (sameClan)
            SetPlayerMarkerForPlayer(i, playerid, SOLID(theirView));
        else if (PlayerInUAV[i] && IsPlayerStreamedIn(playerid, i))
            SetPlayerMarkerForPlayer(i, playerid, SOLID(UAV_ENEMY_RED));
        else
            SetPlayerMarkerForPlayer(i, playerid, HIDE(theirView));
    }
}


stock GetCompanyColor(comp)
{
    switch (comp)
    {
        case 1: return 0xFF0000AA; // Alpha - Rojo
        case 2: return 0x000080AA; // Bravo - Azul Marino
        case 3: return 0xFFA500AA; // Charlie - Naranja
        case 4: return 0xFFFF00AA; // Delta - Amarillo
        case 5: return 0xD3D3D3AA; // Echo - Gris Claro
        case 6: return 0x800000AA; // Foxtrot - Vino Tinto
        case 7: return 0x228B22AA; // Golf - Verde Pasto
        case 8: return 0xF5F5DCAA; // Hotel - Beige
        case 9: return 0x40E0D0AA; // India - Azul Turquesa
        case 10: return 0xFFC0CBAA; // Juliett - Rosa
        case 11: return 0x556B2FAA; // Kilo - Verde Militar
        case 12: return 0xBFFF00AA; // Lima - Lima (Verde Lima)
        case 13: return 0x000000AA; // Mike - Negro
        case 14: return 0x8B4513AA; // November - Marron
        case 15: return 0xFF4500AA; // Oscar - Naranja Quemado
        case 16: return 0xFFD700AA; // Papa - Dorado
        case 17: return 0x4169E1AA; // Quebec - Azul Real
        case 18: return 0xDC143CAA; // Romeo - Rojo Carmesi
        case 19: return 0xC0C0C0AA; // Sierra - Plateado
        case 20: return 0xE2725BAA; // Tango - Terracota
        case 21: return 0x00008BAA; // Uniform - Azul Oscuro
        case 22: return 0x808000AA; // Victor - Verde Oliva
        case 23: return 0xFFBF00AA; // Whiskey - Ambar
        case 24: return 0xFFFFFFAA; // X-ray - Blanco
        case 25: return 0xFFDB58AA; // Yankee - Amarillo Mostaza
        case 26: return 0x0A0A0AAA; // Zulu - Negro Azabache
    }
    return -1;
}

hook OnPlayerConnect(playerid)
{
    PlayerInUAV[playerid] = false;
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    UpdatePlayerMarkers(playerid);
    /* Spawn does not trigger OnPlayerStreamIn for nearby viewers; refresh markers for players within radius so UAV pilots see the new player. */
    new Float:sx, Float:sy, Float:sz;
    GetPlayerPos(playerid, sx, sy, sz);
    foreach (new i : Player)
        if (i != playerid && IsPlayerConnected(i) && IsPlayerInRangeOfPoint(i, UAV_SPAWN_REFRESH_RADIUS, sx, sy, sz))
            UpdatePlayerMarkers(i);
    return 1;
}

hook OnPlayerStreamIn(playerid, forplayerid)
{
    UpdatePlayerMarkers(forplayerid);
    return 1;
}

hook OnPlayerStreamOut(playerid, forplayerid)
{
    UpdatePlayerMarkers(forplayerid);
    return 1;
}

hook OnPlayerStateChange(playerid, PLAYER_STATE:newstate, PLAYER_STATE:oldstate)
{
    if (newstate == PLAYER_STATE_DRIVER)
    {
        new modelid = GetVehicleModel(GetPlayerVehicleID(playerid));
        if (modelid == 593 &&
            !RandomMode[playerid] &&
            (Player[playerid][Class] == CLASS_PILOT || Player[playerid][Class] == CLASS_PILOT_TRANSPORT) &&
            PlayerSubdivision[playerid][Type] == 1)
        {
            PlayerInUAV[playerid] = true;
            UpdatePlayerMarkers(playerid);
        }
    }
    else if (PlayerInUAV[playerid])
    {
        PlayerInUAV[playerid] = false;
        UpdatePlayerMarkers(playerid);
    }
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    if (PlayerInUAV[playerid])
    {
        PlayerInUAV[playerid] = false;
        UpdatePlayerMarkers(playerid);
    }
    return 1;
}