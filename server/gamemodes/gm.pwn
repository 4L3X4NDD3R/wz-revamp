//Includes
#define MIXED_SPELLINGS
#define SAMP_COMPAT
#define PP_SYNTAX_AWAIT
#define PP_SYNTAX_YIELD
#define PP_MULTILINE_AWAIT
#define PP_SYNTAX_@
#define PP_SYNTAX_STRING_OP
#define PP_SYNTAX_FOR_LIST
#define PP_SYNTAX_FOR_MAP

// y_hooks-compatible: return 1 continues the hook chain; negative stops it.
// handler_default treats return 1 as "skip remaining hooks and the original".
#define PP_DEFAULT_PUBLIC_HOOK_METHOD handler_inverted_return

// Global flag to enable/disable zone conquests (accessible from all modules)
new bool:ConquestsEnabled = false;

#include <open.mp>
// #define DEBUG
// #define CEF_AUTH_DEV
// #include <nex-ac_en.lang> //or any other
// #include <nex-ac>
#undef	MAX_PLAYERS
#define MAX_PLAYERS         	(150)

#include <PawnPlus>
forward OnQueryError(errorid, const error[], const callback[], const query[], MySQL:handle);
#include <pp-mysql>
#include <pp_dialogs>
#include <samp_bcrypt>
#include <cef>
#include <Pawn.CMD>
#include <sscanf2>
#include <streamer>
#include <foreach>
#include <weapon-config>
#include <crashdetect>
#include <weapon-data>
#include <colandreas>

// The default AMX stack (4096 cells) was nearly exhausted (compiler estimate ~3080 cells,
// before PawnPlus async tasks copy/restore frames). Running out of it showed up as
// "Stack underflow" + "[PawnPlus] AMX parameter count is out of range" in every timer.
#pragma dynamic 32768

forward UpdateNameTag(playerid);
// forward declaration for GetActiveBoundaryID from boundaries.pwn
forward GetActiveBoundaryID();
forward IsBoundaryStateReady();

#include "modules/cef/cef_chat_redirect.pwn"
#include "modules/connection.pwn"
#include "modules/helpers/helpers.pwn"
#include "modules/cef/cef_browsers.pwn"
#include "modules/cef/cef_debug.pwn"
#include "modules/cef/cef_core.pwn"
#include "modules/player/player.pwn"
#include "modules/systems/ui/auth_cef.pwn"
#include "modules/systems/ui/chat_cef.pwn"
#include "modules/systems/ui/chat_client_cmd.pwn"
#include "modules/systems/ui/hud_cef.pwn"

#include "modules/systems/world/random.pwn"

#include "modules/admin/admin.pwn"
#include "modules/clan/clan.pwn"

#include "modules/systems/player/backpack.pwn"
#include "modules/systems/ui/backpack_cef.pwn"

#include "modules/zones/zones.pwn"
#include "modules/systems/systems.pwn"
#include "modules/maps/maps.pwn"
#include "modules/season/season.pwn"
// #include "modules/systems/antianim.pwn"

// #include "modules/raid/session.pwn"

// FUNCTIONS
main()
{
    bcrypt_set_thread_limit(3);
}

public OnGameModeInit()
{
    CA_Init();

    EnableStuntBonusForAll(false);
    UsePlayerPedAnims();
    DisableInteriorEnterExits();

    // initialize boundaries system
    InitBoundaries();

    return 1;
}

public OnGameModeExit()
{
    return 1;
}

public OnPlayerRequestClass(playerid, classid)
{
    PreloadAnimLibs(playerid);

    // CEF auth overlay replaces the class/spawn UI until the player logs in.
    if (!Player[playerid][Logged])
    {
        CefAuth_OnClassSelect(playerid);
        return 1;
    }

    TogglePlayerSpectating(playerid, true);
    Streamer_ToggleCameraUpdate(playerid, true);

    SetTimerEx("StartIntroCamera", 100, false, "d", playerid);
    return 1;
}

forward StartIntroCamera(playerid);
public StartIntroCamera(playerid)
{
    // PlayAudioStreamForPlayer(playerid, "https://files.catbox.moe/m9hdlz.mp3"); // original song from battefield
    PlayAudioStreamForPlayer(playerid, "https://files.catbox.moe/fcl8nx.mp3");

    InterpolateCameraPos(playerid,
                         3695.4775, 390.6951, 25.0,
                         3695.4036, 472.0558, 25.0,
                         30000, CAMERA_MOVE);

    InterpolateCameraLookAt(playerid,
                            3695.4775, 390.6951, 25.0,
                            3695.4036, 472.0558, 25.0,
                            30000, CAMERA_MOVE);

    Streamer_Update(playerid);

    return 1;
}

public OnPlayerSpawn(playerid)
{
    // Restore player control and clear animations (fix for medkit bug)
    TogglePlayerControllable(playerid, true);
    ClearAnimations(playerid, 1); // Force sync to clear any blocking animations
    
    SetSpawnVariables(playerid);
    // Sync winter effects when player spawns
    SyncPlayerWinterEffects(playerid);
    return 1;
}

public OnPlayerUpdate(playerid)
{
    // Logged turns true a moment before boundaries.pwn assigns b_players[];
    // until then it is B_NONE (-1) and ProcessBoundaries indexes out of bounds.
    if (!RandomMode[playerid] && Player[playerid][Logged] && b_players[playerid] != B_NONE)
    {
        ProcessBoundaries(playerid);
    }
    return 1;
}

public OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    if (!IsPlayerConnected(killerid) || killerid == INVALID_PLAYER_ID)
    {
        ResetKillStreak(playerid);
        return 1;
    }

    if (!CanAwardCombatRewards(killerid))
    {
        ResetKillStreak(playerid);
        return 1;
    }

    if (strcmp(PlayerClan[playerid][ClanID], PlayerClan[killerid][ClanID], true) != 0)
    {
        new scoreReward, moneyReward;
        ProcessKillStreak(killerid, playerid, scoreReward, moneyReward);

        SendDeathMessage(killerid, playerid, reason);

        new newScore = GetPlayerScore(killerid) + scoreReward;
        SetPlayerScore(killerid, newScore);
        Player[killerid][Score] = newScore;

        GivePlayerMoney(killerid, moneyReward);
        CallingCards_OnMoneyChanged(killerid);

        GivePlayerMoney(playerid, -50);
        CallingCards_OnMoneyChanged(playerid);

        RecordCombatKill(killerid, playerid, reason);

        SyncPlayerEconomyTops(killerid);
        SyncPlayerEconomyTops(playerid);
        ShowEnemyDown(killerid, true, moneyReward, scoreReward);
        CefCallingCard_ShowToast(playerid, killerid);
        CefCallingCard_ShowToast(killerid, playerid);
    }
    else
    {
        // Same clan - ally killed (no killstreak progress)
        ResetKillStreak(playerid);
        ShowEnemyDown(killerid, false);
        SetPlayerScore(killerid, GetPlayerScore(killerid) - 1);
        Player[killerid][Score] = GetPlayerScore(killerid);
        GivePlayerMoney(killerid, -100);
        CallingCards_OnMoneyChanged(killerid);
        SyncPlayerEconomyTops(killerid);
    }
    return 1;
}

public OnQueryError(errorid, const error[], const callback[], const query[], MySQL:handle)
{
    printf("[MYSQL ERROR] Error ID: %d", errorid);
    printf("[MYSQL ERROR] Error: %s", error);
    printf("[MYSQL ERROR] Callback: %s", callback);
    printf("[MYSQL ERROR] Query: %s", query);
    printf("[MYSQL ERROR] Handle: %d", _:handle);
    return 1;
}

stock IsValidHexColor(const color[])
{
    // STOCKS
    if (strlen(color) != 10 || color[0] != '0' || color[1] != 'x') return false;
    for (new i = 2; i < 10; i++)
    {
        if (!(('0' <= color[i] <= '9') || ('a' <= color[i] <= 'f') || ('A' <= color[i] <= 'F')))
            return false;
    }
    return true;
}

stock SetSpawnVariables(playerid)
{
    // Inicializar valores base
    if (Player[playerid][VIPLevel] >= 1)
    {
        Backpack[playerid][Medkit] = 3; // VIP base: 3 medkits
        Backpack[playerid][Ammo] = 3; // VIP base: 3 ammo packs
        Backpack[playerid][Plates] = 4; // VIP base: 4 plates
    }
    else
    {
        Backpack[playerid][Medkit] = 1; // Valor por defecto
        Backpack[playerid][Ammo] = 1;
        Backpack[playerid][Plates] = 2;
    }

    // Verificar si el clan tiene zonas conquistadas tipo medkit
    new bool:hasMedkitZone = false;
    new bool:hasAmmoZone = false;
    
    for (new zone = 0; zone < MAX_ZONES; zone++)  // nota omar: no usar bucles, llevar una variable global, pero por ahora no preocuparse XD
    {
        if (PlayerClan[playerid][ClanID] > 0 && ZoneData[zone][ClanID] == PlayerClan[playerid][ClanID])
        {
            if (ZoneData[zone][Type] == ZONE_TYPE_MEDKIT)
            {
                hasMedkitZone = true;
            }
            else if (ZoneData[zone][Type] == ZONE_TYPE_AMMO)
            {
                hasAmmoZone = true;
            }
            
            // Si ya encontramos ambas zonas, salir del loop
            if (hasMedkitZone && hasAmmoZone)
                break;
        }
    }

    // Aplicar bonus de zonas (suma +1 a los valores base)
    if (hasMedkitZone)
    {
        Backpack[playerid][Medkit]++;
        SendWZMessage(playerid, COLOR_GREEN,
                      "Tu clan posee una zona de salud: has recibido un botiquin extra.");
    }
    
    if (hasAmmoZone)
    {
        Backpack[playerid][Ammo]++;
        SendWZMessage(playerid, COLOR_GREEN,
                      "Tu clan posee una zona de municion: has recibido un paquete de municion extra.");
    }

    return 1;
}

CMD:comandos(playerid, params[])
{
    SendWZMessage(playerid, COLOR_GREEN, "[1]: /skin, /debug, /random, /v, /p, /bino, /p(aracaidas), /reportar, /rb");
    SendWZMessage(playerid, COLOR_GREEN, "[2]: /pm, /nog(lobal), /nopm, /c(ompany), /cc, /curar, /darm, /curar, /reparar, /ve");
    SendWZMessage(playerid, COLOR_GREEN, "[3]: /quitararma, /nocturna, /termica");
    return 1;
}

CMD:ayuda(playerid, params[])
{
    SendWZMessage(playerid, COLOR_GREEN, "[1]: /skin, /debug, /random, /v, /p, /bino, /p(aracaidas), /reportar, /rb");
    SendWZMessage(playerid, COLOR_GREEN, "[2]: /pm, /nog(lobal), /nopm, /c(ompany), /cc, /curar, /darm, /curar, /reparar, /ve");
    SendWZMessage(playerid, COLOR_GREEN, "[3]: /quitararma, /nocturna, /termica");
    return 1;
}

// get spawn coordinates for players without clan based on active boundary
stock GetNoClanSpawnForBoundary(boundaryID, &Float:x, &Float:y, &Float:z, &Float:angle)
{
    // default spawn coordinates (fallback)
    // these will be replaced by user with actual coordinates for each boundary
    switch(boundaryID)
    {
        case 0: // BOUNDARY_LOS_SANTOS
        {
            x = 1666.7269;
            y = -1276.3809;
            z = 14.7788;
            angle = 178.5226;
        }
        case 1: // BOUNDARY_SAN_FIERRO
        {
            x = -2513.8545;
            y = -22.7155;
            z = 25.6172;
            angle = 270.7791;
        }
        case 2: // BOUNDARY_LAS_VENTURAS
        {
            x = 2507.3674;
            y = 1262.5925;
            z = 10.8203;
            angle = 177.3971;
        }
        case 3: // BOUNDARY_RED_COUNTRY
        {
            x = 770.7403;
            y = 356.9958;
            z = 19.8538;
            angle = 119.9667;
        }
        case 4: // BOUNDARY_TIERRA_ROBADA
        {
            x = -1939.5250;
            y = 2380.5610;
            z = 49.6953;
            angle = 285.7924;
        }
        default:
        {
            // fallback to Los Santos spawn
            x = 1666.7269;
            y = -1276.3809;
            z = 14.7788;
            angle = 178.5226;
        }
    }
    return 1;
}

// spawn with initial variables to players without clan
stock Spawn(playerid)
{
    if (PlayerClan[playerid][ClanID] > 0)
    {
        return 0;
    }

    // get active boundary ID
    new activeBoundaryID = GetActiveBoundaryID();
    
    // get spawn coordinates for this boundary
    new Float:spawnX, Float:spawnY, Float:spawnZ, Float:spawnAngle;
    GetNoClanSpawnForBoundary(activeBoundaryID, spawnX, spawnY, spawnZ, spawnAngle);

    // set spawn info with boundary-specific coordinates
    SetSpawnInfo(playerid, 0, Player[playerid][Skin], spawnX, spawnY, spawnZ, spawnAngle);
    GivePlayerMoney(playerid, Player[playerid][Money]);
    SetPlayerScore(playerid, Player[playerid][Score]);

    TogglePlayerSpectating(playerid, false);
    TogglePlayerControllable(playerid, true);
    TextDrawHideForPlayer(playerid, black_screen);

    new skin = GetPlayerSkin(playerid);
    if (skin == 0)
    {
        SetPlayerSkin(playerid, 287);
    }

    Streamer_ToggleCameraUpdate(playerid, false);

    SpawnPlayer(playerid);

    // Sync winter effects when player spawns without clan
    SyncPlayerWinterEffects(playerid);
    
    return 1;
}
