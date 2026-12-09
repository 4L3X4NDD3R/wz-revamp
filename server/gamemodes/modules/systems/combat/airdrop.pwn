#include <pp-hooks>

#include <colandreas>

#define MAX_AIRDROPS         10
#define AIRDROP_RANGE        5.0
#define AIRDROP_MIN_HEIGHT   50.0
#define AIRDROP_MAX_USES     3
#define MAX_AIRDROP_SUPPLY   2   // charges per spawn / resupply (/rb at base or vehicle zone)

// object models
#define AIRDROP_MODEL_CRATE  1431   // army crate - persists after landing
#define AIRDROP_MODEL_PARA   18849  // parachute visual above the crate during descent

// units/second for the crate descent
#define AIRDROP_DROP_SPEED   20.0

enum E_AIRDROP
{
    bool:Active,
    OwnerClanID,          // integer clan ID of the pilot who dropped it
    ParaObj,              // dynamic object ID of the parachute visual (destroyed on landing)
    CrateObj,             // dynamic object ID of the crate (persists after landing)
    Float:LandX,          // final landing X
    Float:LandY,          // final landing Y
    Float:LandZ,          // final landing Z (slightly above terrain)
    Float:MidX,           // mid-point X for animated drift
    Float:MidY,           // mid-point Y for animated drift
    Float:MidZ,           // mid-point Z for animated drift
    Text3D:LabelID,
    bool:Landed,
    FallPhase,            // 0=falling to mid-point, 1=falling to ground, 2=landed
    UsesLeft,
    IconTimer,            // timer handle for the 15s map icon
    CleanupTimer          // timer handle for auto-cleanup after 5 minutes if uncollected
}

new AirdropData[MAX_AIRDROPS][E_AIRDROP];
new AirdropSupplyCount[MAX_PLAYERS]; // supply charges available per pilot

// ----------------------------------------------------------------
// Internal helpers
// ----------------------------------------------------------------

static FindFreeAirdropSlot()
{
    for (new i = 0; i < MAX_AIRDROPS; i++)
        if (!AirdropData[i][Active]) return i;
    return -1;
}

static UpdateAirdropLabel(slot)
{
    new labelText[64];
    format(labelText, sizeof(labelText),
        "[!] Suministros (/carga) - %d uso%s",
        AirdropData[slot][UsesLeft],
        AirdropData[slot][UsesLeft] == 1 ? "" : "s");
    UpdateDynamic3DTextLabelText(AirdropData[slot][LabelID], 0xFFFF00FF, labelText);
}

static CleanAirdrop(slot)
{
    if (IsValidDynamicObject(AirdropData[slot][ParaObj]))
        DestroyDynamicObject(AirdropData[slot][ParaObj]);

    if (IsValidDynamicObject(AirdropData[slot][CrateObj]))
        DestroyDynamicObject(AirdropData[slot][CrateObj]);

    if (IsValidDynamic3DTextLabel(AirdropData[slot][LabelID]))
        DestroyDynamic3DTextLabel(AirdropData[slot][LabelID]);

    if (AirdropData[slot][IconTimer] != INVALID_TIMER)
    {
        KillTimer(AirdropData[slot][IconTimer]);
        AirdropData[slot][IconTimer] = INVALID_TIMER;
        foreach (new p : Player)
        {
            if (!IsPlayerConnected(p)) continue;
            if (PlayerClan[p][ClanID] != AirdropData[slot][OwnerClanID]) continue;
            RemovePlayerMapIcon(p, slot + 1);
        }
    }

    if (AirdropData[slot][CleanupTimer] != INVALID_TIMER)
    {
        KillTimer(AirdropData[slot][CleanupTimer]);
        AirdropData[slot][CleanupTimer] = INVALID_TIMER;
    }

    AirdropData[slot][Active]      = false;
    AirdropData[slot][OwnerClanID] = 0;
    AirdropData[slot][ParaObj]     = -1;
    AirdropData[slot][CrateObj]    = -1;
    AirdropData[slot][LabelID]     = Text3D:INVALID_3DTEXT_ID;
    AirdropData[slot][Landed]      = false;
    AirdropData[slot][FallPhase]   = 0;
    AirdropData[slot][UsesLeft]    = 0;
    AirdropData[slot][IconTimer]    = INVALID_TIMER;
    AirdropData[slot][CleanupTimer] = INVALID_TIMER;
    AirdropData[slot][LandX]       = 0.0;
    AirdropData[slot][LandY]       = 0.0;
    AirdropData[slot][LandZ]       = 0.0;
    AirdropData[slot][MidX]        = 0.0;
    AirdropData[slot][MidY]        = 0.0;
    AirdropData[slot][MidZ]        = 0.0;
}

// Drop every crate. Story fights do not keep county airdrops.
stock Airdrop_CancelAll()
{
    for (new i = 0; i < MAX_AIRDROPS; i++)
    {
        if (AirdropData[i][Active])
            CleanAirdrop(i);
    }
    printf("[airdrop] cancelled for story");
    return 1;
}

// ----------------------------------------------------------------
// Init
// ----------------------------------------------------------------

hook OnGameModeInit()
{
    for (new i = 0; i < MAX_AIRDROPS; i++)
    {
        AirdropData[i][Active]      = false;
        AirdropData[i][OwnerClanID] = 0;
        AirdropData[i][ParaObj]     = -1;
        AirdropData[i][CrateObj]    = -1;
        AirdropData[i][LabelID]     = Text3D:INVALID_3DTEXT_ID;
        AirdropData[i][Landed]      = false;
        AirdropData[i][FallPhase]   = 0;
        AirdropData[i][UsesLeft]    = 0;
        AirdropData[i][IconTimer]    = INVALID_TIMER;
        AirdropData[i][CleanupTimer] = INVALID_TIMER;
        AirdropData[i][MidX]        = 0.0;
        AirdropData[i][MidY]        = 0.0;
        AirdropData[i][MidZ]        = 0.0;
    }
    return 1;
}

hook OnPlayerConnect(playerid)
{
    AirdropSupplyCount[playerid] = MAX_AIRDROP_SUPPLY;
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    AirdropSupplyCount[playerid] = MAX_AIRDROP_SUPPLY;
    return 1;
}

forward RemoveAirdropIcon(slot);
public RemoveAirdropIcon(slot)
{
    if (slot < 0 || slot >= MAX_AIRDROPS) return 0;
    AirdropData[slot][IconTimer] = INVALID_TIMER;
    foreach (new p : Player)
    {
        if (!IsPlayerConnected(p)) continue;
        if (PlayerClan[p][ClanID] != AirdropData[slot][OwnerClanID]) continue;
        RemovePlayerMapIcon(p, slot + 1);
    }
    return 1;
}

forward AirdropAutoCleanup(slot);
public AirdropAutoCleanup(slot)
{
    if (slot < 0 || slot >= MAX_AIRDROPS) return 0;
    if (!AirdropData[slot][Active]) return 0;
    AirdropData[slot][CleanupTimer] = INVALID_TIMER;
    CleanAirdrop(slot);
    return 1;
}

// called by bomb.pwn's EnableControlAfterReplenish via CallLocalFunction
forward ReloadAirdropSupply(playerid);
public ReloadAirdropSupply(playerid)
{
    AirdropSupplyCount[playerid] = MAX_AIRDROP_SUPPLY;
    new reloadMsg[64];
    format(reloadMsg, sizeof(reloadMsg), "suministros aereos recargados (%d/%d).", MAX_AIRDROP_SUPPLY, MAX_AIRDROP_SUPPLY);
    SendWZMessage(playerid, COLOR_GREEN, reloadMsg);
    return 1;
}

// ----------------------------------------------------------------
// Drop logic
// ----------------------------------------------------------------

stock DropAirdrop(playerid)
{
    if (RandomMode[playerid])
        return SendClientMessage(playerid, COLOR_ERROR, "No puedes usar suministros aereos en modo random.");

    if (PlayerClan[playerid][ClanID] == 0)
        return SendClientMessage(playerid, COLOR_ERROR, "Debes pertenecer a un clan para usar suministros aereos.");

    if (AirdropSupplyCount[playerid] <= 0)
        return SendClientMessage(playerid, COLOR_ERROR, "[AIRDROP] sin cargas. usa /rb en tu base para reabastecerte.");

    new slot = FindFreeAirdropSlot();
    if (slot == -1)
        return SendClientMessage(playerid, COLOR_ERROR, "No hay slots de airdrop disponibles.");

    new Float:x, Float:y, Float:z;
    GetVehiclePos(GetPlayerVehicleID(playerid), x, y, z);

    new Float:groundZ;
    CA_FindZ_For2DCoord(x, y, groundZ);

    new Float:height = z - groundZ;
    if (height < AIRDROP_MIN_HEIGHT)
    {
        format(szString, sizeof(szString),
            "Sube al menos %.0f metros mas para lanzar suministros.",
            AIRDROP_MIN_HEIGHT - height);
        return SendClientMessage(playerid, COLOR_ERROR, szString);
    }

    // animated lateral drift: two segments so the crate visibly drifts sideways during descent
    new Float:landX = x + float(random(40) - 20);
    new Float:landY = y + float(random(40) - 20);
    new Float:landZ = groundZ + 0.5;  // slight offset so the crate sits visibly on the surface

    // mid-point: 40% of total lateral offset, halfway in altitude
    new Float:midX = x + (landX - x) * 0.4;
    new Float:midY = y + (landY - y) * 0.4;
    new Float:midZ = landZ + (z - landZ) * 0.5;

    new crateObj = CreateDynamicObject(AIRDROP_MODEL_CRATE, x, y, z,       0.0, 0.0, 0.0);
    new paraObj  = CreateDynamicObject(AIRDROP_MODEL_PARA,  x, y, z + 6.0, 0.0, 0.0, 0.0);

    MoveDynamicObject(crateObj, midX, midY, midZ,       AIRDROP_DROP_SPEED);
    MoveDynamicObject(paraObj,  midX, midY, midZ + 6.0, AIRDROP_DROP_SPEED);

    AirdropData[slot][Active]      = true;
    AirdropData[slot][OwnerClanID] = PlayerClan[playerid][ClanID];
    AirdropData[slot][CrateObj]    = crateObj;
    AirdropData[slot][ParaObj]     = paraObj;
    AirdropData[slot][LandX]       = landX;
    AirdropData[slot][LandY]       = landY;
    AirdropData[slot][LandZ]       = landZ;
    AirdropData[slot][MidX]        = midX;
    AirdropData[slot][MidY]        = midY;
    AirdropData[slot][MidZ]        = midZ;
    AirdropData[slot][Landed]      = false;
    AirdropData[slot][FallPhase]   = 0;
    AirdropData[slot][UsesLeft]    = AIRDROP_MAX_USES;
    AirdropData[slot][LabelID]     = Text3D:INVALID_3DTEXT_ID;

    AirdropSupplyCount[playerid]--;

    if (AirdropSupplyCount[playerid] <= 0)
    {
        SendClientMessage(playerid, 0xFFFF00FF, "[AIRDROP] suministros lanzados.");
        SendClientMessage(playerid, COLOR_ERROR, "[AIRDROP] sin cargas. vuelve a tu base y usa /rb para reabastecerte.");
    }
    else
    {
        format(szString, sizeof(szString), "[AIRDROP] suministros lanzados. cargas restantes: %d/%d.",
            AirdropSupplyCount[playerid], MAX_AIRDROP_SUPPLY);
        SendClientMessage(playerid, 0xFFFF00FF, szString);
    }
    return 1;
}

// ----------------------------------------------------------------
// KEY_NO in Andromada (model 592) triggers the drop
// ----------------------------------------------------------------

hook OnPlayerKeyStateChange(playerid, KEY:newkeys, KEY:oldkeys)
{
    if (newkeys & KEY_NO && !(oldkeys & KEY_NO))
    {
        if (IsPlayerInAnyVehicle(playerid) && GetPlayerVehicleSeat(playerid) == 0)
        {
            if (GetVehicleModel(GetPlayerVehicleID(playerid)) == 592)
            {
                DropAirdrop(playerid);
            }
        }
    }
    return 1;
}

// ----------------------------------------------------------------
// Crate descent: two-phase movement with lateral drift
// Phase 0: crate reaches mid-point -> redirect to final ground position
// Phase 1: crate reaches ground    -> destroy parachute, create label, notify clan
// ----------------------------------------------------------------

hook OnDynamicObjectMoved(objectid)
{
    for (new i = 0; i < MAX_AIRDROPS; i++)
    {
        if (!AirdropData[i][Active] || AirdropData[i][Landed]) continue;
        if (AirdropData[i][CrateObj] != objectid) continue;

        if (AirdropData[i][FallPhase] == 0)
        {
            // mid-point reached: continue to final ground position
            AirdropData[i][FallPhase] = 1;

            MoveDynamicObject(AirdropData[i][CrateObj],
                AirdropData[i][LandX], AirdropData[i][LandY], AirdropData[i][LandZ],
                AIRDROP_DROP_SPEED);

            if (IsValidDynamicObject(AirdropData[i][ParaObj]))
                MoveDynamicObject(AirdropData[i][ParaObj],
                    AirdropData[i][LandX], AirdropData[i][LandY], AirdropData[i][LandZ] + 6.0,
                    AIRDROP_DROP_SPEED);
        }
        else
        {
            // ground reached: destroy parachute, crate stays visible
            if (IsValidDynamicObject(AirdropData[i][ParaObj]))
                DestroyDynamicObject(AirdropData[i][ParaObj]);
            AirdropData[i][ParaObj] = -1;

            AirdropData[i][Landed]    = true;
            AirdropData[i][FallPhase] = 2;

            // 3D label above the crate
            new labelText[64];
            format(labelText, sizeof(labelText), "[!] Suministros (/carga) - %d usos", AIRDROP_MAX_USES);
            AirdropData[i][LabelID] = CreateDynamic3DTextLabel(
                labelText, 0xFFFF00FF,
                AirdropData[i][LandX], AirdropData[i][LandY], AirdropData[i][LandZ] + 1.5,
                12.0);

            // notify clan members and show map icon for 15 seconds
            new clanid = AirdropData[i][OwnerClanID];
            foreach (new p : Player)
            {
                if (!IsPlayerConnected(p)) continue;
                if (PlayerClan[p][ClanID] != clanid) continue;

                format(szString, sizeof(szString),
                    "[AIRDROP] suministros aterrizados en (%.0f, %.0f). usa /carga.",
                    AirdropData[i][LandX], AirdropData[i][LandY]);
                SendClientMessage(p, 0xFFFF00FF, szString);

                // icon slot = airdrop slot + 1 (slot 0 reserved by marker.pwn)
                SetPlayerMapIcon(p, i + 1, AirdropData[i][LandX], AirdropData[i][LandY], AirdropData[i][LandZ], 56, 0, MAPICON_GLOBAL);
            }

            AirdropData[i][IconTimer]    = SetTimerEx("RemoveAirdropIcon",  15000,      false, "i", i);
            AirdropData[i][CleanupTimer] = SetTimerEx("AirdropAutoCleanup", 5 * 60000, false, "i", i);
        }

        break;
    }
    return 1;
}

// ----------------------------------------------------------------
// /carga - collect the airdrop
// ----------------------------------------------------------------

CMD:carga(playerid, params[])
{
    new clanid = PlayerClan[playerid][ClanID];
    if (clanid == 0)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No perteneces a ningun clan.");

    new bool:nearForeign = false;

    for (new i = 0; i < MAX_AIRDROPS; i++)
    {
        if (!AirdropData[i][Active] || !AirdropData[i][Landed]) continue;

        if (!IsPlayerInRangeOfPoint(playerid, AIRDROP_RANGE,
                AirdropData[i][LandX], AirdropData[i][LandY], AirdropData[i][LandZ]))
            continue;

        if (AirdropData[i][OwnerClanID] != clanid)
        {
            nearForeign = true;
            continue;
        }

        // full health and armour
        SetPlayerHealth(playerid, 100.0);
        SetPlayerArmour(playerid, 100.0);

        // top off all equipped weapons to class max without exceeding it
        new E_CLASSES:classid = E_CLASSES:Player[playerid][Class];
        for (new wslot = 0; wslot <= 12; wslot++)
        {
            new weaponid, currentAmmo;
            GetPlayerWeaponData(playerid, wslot, weaponid, currentAmmo);
            if (weaponid == 0) continue;

            new maxCap = GetMaxAmmo(classid, weaponid);
            if (maxCap > 0 && currentAmmo < maxCap)
                GivePlayerWeapon(playerid, weaponid, maxCap - currentAmmo);
        }

        // restore backpack respecting VIP level
        if (Player[playerid][VIPLevel] >= 1)
        {
            Backpack[playerid][Medkit] = 3;
            Backpack[playerid][Ammo]   = 3;
            Backpack[playerid][Plates] = 4;
        }
        else
        {
            Backpack[playerid][Medkit] = 1;
            Backpack[playerid][Ammo]   = 1;
            Backpack[playerid][Plates] = 2;
        }

        SendWZMessage(playerid, COLOR_GREEN, "suministros recogidos. salud, armadura, balas y mochila restaurados.");

        AirdropData[i][UsesLeft]--;

        if (AirdropData[i][UsesLeft] <= 0)
        {
            CleanAirdrop(i);
        }
        else
        {
            UpdateAirdropLabel(i);
        }
        return 1;
    }

    if (nearForeign)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Estos suministros no pertenecen a tu clan.");

    return SendWZMessage(playerid, COLOR_CRIMSON, "No hay suministros cerca.");
}
