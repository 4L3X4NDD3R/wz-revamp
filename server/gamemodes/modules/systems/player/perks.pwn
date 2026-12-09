#include <pp-hooks>

// Perks per canonical cycle: progress, purchases and loadout reset when a clan wins a canonical event.
// Effects live in perks_effects.pwn, the CEF panel in ui/perks_cef.pwn.

#define PERK_COUNT              (16)
#define PERK_SLOTS              (3)
#define PERK_SWAP_WINDOW_SECS   (15)
#define PERK_SWAP_MAX_SECS      (60)

#define PERK_BRANCH_COMBAT      (0)
#define PERK_BRANCH_SURVIVAL    (1)
#define PERK_BRANCH_TACTICAL    (2)

#define PERK_KIND_ACTIVE        (0)
#define PERK_KIND_PASSIVE       (1)

#define PERK_UNLOCK_NONE        (0)
#define PERK_UNLOCK_KILLS       (1)
#define PERK_UNLOCK_CAPTURES    (2)
#define PERK_UNLOCK_EVENTS      (3)
#define PERK_UNLOCK_TYPES       (4)

#define PERK_STATE_LOCKED       (0)
#define PERK_STATE_AVAILABLE    (1)
#define PERK_STATE_OWNED        (2)

#define PERK_SWAP_OK            (0)
#define PERK_SWAP_CLOSED        (1)
#define PERK_SWAP_CANON         (2)

// Must match EV_KIND_CANON in season_config.pwn (included after this file).
#define PERK_SEASON_KIND_CANON  (2)

#define COLOR_PERKS             0xE0B341FF

enum
{
    PERK_CALI,
    PERK_JOHN_WICK,
    PERK_ADRENALINA,
    PERK_CAITLYN,
    PERK_CARRONERO,
    PERK_WOLVERINE,
    PERK_HUMAN_TORCH,
    PERK_IRON_BONES,
    PERK_KEVLAR,
    PERK_ULTIMO_ALIENTO,
    PERK_PUNISHER,
    PERK_ANTI_EXPLOSIVOS,
    PERK_SANADOR,
    PERK_MANADA,
    PERK_TERRITORIO,
    PERK_LOBO_SOLITARIO
}

// Index order must match the enum above; effects are bound to these keys.
new const PerkKeys[PERK_COUNT][20] = {
    "cali",
    "john_wick",
    "adrenalina",
    "caitlyn",
    "carronero",
    "wolverine",
    "human_torch",
    "iron_bones",
    "kevlar",
    "ultimo_aliento",
    "punisher",
    "anti_explosivos",
    "sanador",
    "manada",
    "territorio",
    "lobo_solitario"
};

enum E_PERK_DEF
{
    PerkName[32],
    PerkDesc[128],
    PerkBranch,
    PerkKind,
    PerkUnlockType,
    PerkUnlockAmount,
    PerkPrice,
    PerkSortOrder,
    bool:PerkDefined
}

new PerkDefs[PERK_COUNT][E_PERK_DEF];

new gPerksCycleId = 0;
new bool:gPerksReady = false;
new bool:gPerksCanonLock = false;

new PerkProgress[MAX_PLAYERS][PERK_UNLOCK_TYPES];
new PerkOwned[MAX_PLAYERS];
new PerkSlot[MAX_PLAYERS][PERK_SLOTS];
new bool:PerkPlayerLoaded[MAX_PLAYERS];
new PerkLoadSerial[MAX_PLAYERS];
new PerkSpawnAt[MAX_PLAYERS];
new bool:PerkSwapHeld[MAX_PLAYERS];

forward Perks_Boot();
forward bool:Perks_HasEquipped(playerid, perk);
forward bool:Perks_IsOwned(playerid, perk);
forward bool:Perks_IsPlayerLoaded(playerid);
forward Perks_ResetEffects(playerid);
forward Perks_OnEquipped(playerid, perk);
forward bool:Perks_IsPassiveActive(playerid, perk);
forward CefPerks_Refresh(playerid);
forward CefPerks_RefreshAll();
forward bool:Season_IsActive();

// Perks only exist inside an active season: preseason and the gap between seasons play without them.
stock bool:Perks_IsEnabled()
{
    return Season_IsActive();
}

/* ------------------------------------------------------------------ */
/*  Tables and boot                                                    */
/* ------------------------------------------------------------------ */

stock Perks_CreateTables()
{
    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `perk_defs` (\
        `key` VARCHAR(32) NOT NULL PRIMARY KEY,\
        `name` VARCHAR(32) NOT NULL,\
        `description` VARCHAR(128) NOT NULL DEFAULT '',\
        `branch` TINYINT NOT NULL DEFAULT 0,\
        `kind` TINYINT NOT NULL DEFAULT 0,\
        `unlock_type` TINYINT NOT NULL DEFAULT 0,\
        `unlock_amount` INT NOT NULL DEFAULT 0,\
        `price` INT NOT NULL DEFAULT 0,\
        `sort_order` INT NOT NULL DEFAULT 0)", "", "");

    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `perk_cycles` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `started_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,\
        `ended_at` DATETIME DEFAULT NULL,\
        `ended_by_event_id` INT DEFAULT NULL)", "", "");

    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `perk_progress` (\
        `cycle_id` INT NOT NULL,\
        `user_id` INT NOT NULL,\
        `kills` INT NOT NULL DEFAULT 0,\
        `captures` INT NOT NULL DEFAULT 0,\
        `hourly_events` INT NOT NULL DEFAULT 0,\
        `slot1` VARCHAR(32) NOT NULL DEFAULT '',\
        `slot2` VARCHAR(32) NOT NULL DEFAULT '',\
        `slot3` VARCHAR(32) NOT NULL DEFAULT '',\
        PRIMARY KEY (`cycle_id`, `user_id`))", "", "");

    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `perk_unlocks` (\
        `cycle_id` INT NOT NULL,\
        `user_id` INT NOT NULL,\
        `perk_key` VARCHAR(32) NOT NULL,\
        `price_paid` INT NOT NULL DEFAULT 0,\
        `bought_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,\
        PRIMARY KEY (`cycle_id`, `user_id`, `perk_key`))", "", "");

    // branch: 0 combat 1 survival 2 tactical. kind: 0 active 1 passive. unlock_type: 1 kills 2 captures 3 events.
    mysql_tquery(Connection,
                 "INSERT IGNORE INTO `perk_defs` \
                  (`key`, `name`, `description`, `branch`, `kind`, `unlock_type`, `unlock_amount`, `price`, `sort_order`) VALUES \
                  ('cali', 'Cali', 'Tus cuchillazos hacen el doble de dano.', 0, 0, 1, 15, 6000, 10), \
                  ('john_wick', 'John Wick', 'Pistolas +30% de dano, el resto de armas de fuego -15%.', 0, 0, 1, 30, 10000, 20), \
                  ('adrenalina', 'Adrenalina', 'Cada kill te devuelve 20 de vida.', 0, 0, 1, 25, 9000, 30), \
                  ('caitlyn', 'Caitlyn', 'El francotirador hace 25% mas de dano.', 0, 0, 1, 40, 14000, 40), \
                  ('carronero', 'Carronero', 'Cada kill te recarga municion del arma que llevas.', 0, 0, 1, 10, 5000, 50)", "", "");

    mysql_tquery(Connection,
                 "INSERT IGNORE INTO `perk_defs` \
                  (`key`, `name`, `description`, `branch`, `kind`, `unlock_type`, `unlock_amount`, `price`, `sort_order`) VALUES \
                  ('wolverine', 'Wolverine', 'Quieto y sin recibir dano 4 s, regeneras 2 de vida por segundo.', 1, 0, 2, 5, 12000, 10), \
                  ('human_torch', 'Human Torch', 'El fuego no te hace dano.', 1, 0, 2, 3, 6000, 20), \
                  ('iron_bones', 'Iron Bones', 'Las caidas no te hacen dano.', 1, 0, 1, 5, 5000, 30), \
                  ('kevlar', 'Kevlar', 'Spawneas con una placa de armadura extra.', 1, 0, 2, 4, 8000, 40), \
                  ('ultimo_aliento', 'Ultimo Aliento', 'Bajo 20 de vida recibes 40% menos dano por 5 s. Recarga 2 min.', 1, 0, 3, 2, 15000, 50)", "", "");

    mysql_tquery(Connection,
                 "INSERT IGNORE INTO `perk_defs` \
                  (`key`, `name`, `description`, `branch`, `kind`, `unlock_type`, `unlock_amount`, `price`, `sort_order`) VALUES \
                  ('punisher', 'Punisher', 'Pulsa H: inmune a las balas 15 s. Recarga 5 min.', 2, 0, 3, 4, 25000, 10), \
                  ('anti_explosivos', 'Anti Explosivos', 'Ningun explosivo te hace dano: C4, bombardeos, morteros y granadas.', 2, 0, 3, 3, 20000, 20), \
                  ('sanador', 'Sanador', 'Tus /curar tambien dan 25 de chaleco.', 2, 0, 2, 6, 7000, 30), \
                  ('manada', 'Manada', '5 o mas miembros de tu clan activos: spawneas con 120 de vida.', 1, 1, 0, 0, 0, 100), \
                  ('territorio', 'Territorio', 'Dentro de una zona de tu clan regeneras 1 de vida cada 3 s.', 1, 1, 0, 0, 0, 110), \
                  ('lobo_solitario', 'Lobo Solitario', 'Sin companeros de clan a 60 m: +10% de dano.', 0, 1, 0, 0, 0, 120)", "", "");

    SetTimer("Perks_Boot", 1500, false);
    return 1;
}

stock Perks_IndexOfKey(const key[])
{
    if (key[0] == EOS)
        return -1;
    for (new i = 0; i < PERK_COUNT; i++)
    {
        if (!strcmp(PerkKeys[i], key, true))
            return i;
    }
    return -1;
}

public Perks_Boot()
{
    yield 1;
    await mysql_aquery(Connection,
        "SELECT `key`, `name`, `description`, `branch`, `kind`, `unlock_type`, `unlock_amount`, `price`, `sort_order` FROM `perk_defs`");

    for (new i = 0; i < PERK_COUNT; i++)
        PerkDefs[i][PerkDefined] = false;

    new rows = cache_num_rows(), defCount = 0;
    for (new r = 0; r < rows; r++)
    {
        new key[32];
        cache_get_value_name(r, "key", key, sizeof key);
        new idx = Perks_IndexOfKey(key);
        if (idx == -1)
            continue;

        cache_get_value_name(r, "name", PerkDefs[idx][PerkName], 32);
        cache_get_value_name(r, "description", PerkDefs[idx][PerkDesc], 128);
        cache_get_value_name_int(r, "branch", PerkDefs[idx][PerkBranch]);
        cache_get_value_name_int(r, "kind", PerkDefs[idx][PerkKind]);
        cache_get_value_name_int(r, "unlock_type", PerkDefs[idx][PerkUnlockType]);
        cache_get_value_name_int(r, "unlock_amount", PerkDefs[idx][PerkUnlockAmount]);
        cache_get_value_name_int(r, "price", PerkDefs[idx][PerkPrice]);
        cache_get_value_name_int(r, "sort_order", PerkDefs[idx][PerkSortOrder]);
        if (PerkDefs[idx][PerkUnlockType] < 0 || PerkDefs[idx][PerkUnlockType] >= PERK_UNLOCK_TYPES)
            PerkDefs[idx][PerkUnlockType] = PERK_UNLOCK_NONE;
        PerkDefs[idx][PerkDefined] = true;
        defCount++;
    }

    await mysql_aquery(Connection,
        "SELECT `id` FROM `perk_cycles` WHERE `ended_at` IS NULL ORDER BY `id` DESC LIMIT 1");
    if (cache_num_rows())
    {
        cache_get_value_name_int(0, "id", gPerksCycleId);
    }
    else
    {
        await mysql_aquery(Connection, "INSERT INTO `perk_cycles` (`started_at`) VALUES (NOW())");
        gPerksCycleId = cache_insert_id();
    }

    gPerksReady = true;
    printf("[perks] cycle %d, %d defs", gPerksCycleId, defCount);

    foreach (new i : Player)
    {
        if (Player[i][Logged] && !PerkPlayerLoaded[i])
            Perks_LoadPlayer(i);
    }
    return 1;
}

/* ------------------------------------------------------------------ */
/*  Player state                                                       */
/* ------------------------------------------------------------------ */

stock Perks_ResetPlayer(playerid)
{
    for (new t = 0; t < PERK_UNLOCK_TYPES; t++)
        PerkProgress[playerid][t] = 0;
    for (new s = 0; s < PERK_SLOTS; s++)
        PerkSlot[playerid][s] = -1;
    PerkOwned[playerid] = 0;
    PerkPlayerLoaded[playerid] = false;
    Perks_ResetEffects(playerid);
    return 1;
}

stock bool:Perks_IsPlayerLoaded(playerid)
{
    return PerkPlayerLoaded[playerid];
}

stock bool:Perks_IsOwned(playerid, perk)
{
    if (perk < 0 || perk >= PERK_COUNT)
        return false;
    return (PerkOwned[playerid] & (1 << perk)) != 0;
}

stock bool:Perks_HasEquipped(playerid, perk)
{
    if (!PerkPlayerLoaded[playerid] || !Perks_IsEnabled())
        return false;
    for (new s = 0; s < PERK_SLOTS; s++)
    {
        if (PerkSlot[playerid][s] == perk)
            return true;
    }
    return false;
}

stock Perks_GetProgress(playerid, perk)
{
    new type = PerkDefs[perk][PerkUnlockType];
    if (type <= PERK_UNLOCK_NONE || type >= PERK_UNLOCK_TYPES)
        return 0;
    return PerkProgress[playerid][type];
}

stock Perks_GetState(playerid, perk)
{
    if (Perks_IsOwned(playerid, perk))
        return PERK_STATE_OWNED;
    if (Perks_GetProgress(playerid, perk) >= PerkDefs[perk][PerkUnlockAmount])
        return PERK_STATE_AVAILABLE;
    return PERK_STATE_LOCKED;
}

stock bool:Perks_IsBuyable(perk)
{
    return PerkDefs[perk][PerkDefined] && PerkDefs[perk][PerkKind] == PERK_KIND_ACTIVE;
}

stock Perks_FormatRequirement(perk, output[], len)
{
    new amount = PerkDefs[perk][PerkUnlockAmount];
    switch (PerkDefs[perk][PerkUnlockType])
    {
        case PERK_UNLOCK_KILLS: format(output, len, "Mata a %d jugadores en este ciclo", amount);
        case PERK_UNLOCK_CAPTURES: format(output, len, "Captura %d zonas en este ciclo", amount);
        case PERK_UNLOCK_EVENTS: format(output, len, "Gana %d eventos de temporada con tu clan", amount);
        default: format(output, len, "Sin requisito");
    }
    return 1;
}

stock Perks_SlotKey(playerid, slot, output[], len)
{
    new perk = PerkSlot[playerid][slot];
    if (perk < 0 || perk >= PERK_COUNT)
        output[0] = EOS;
    else
        format(output, len, "%s", PerkKeys[perk]);
    return 1;
}

stock Perks_SaveProgress(playerid)
{
    if (!PerkPlayerLoaded[playerid] || Player[playerid][ID] <= 0 || gPerksCycleId <= 0)
        return 0;

    new s1[20], s2[20], s3[20], query[512];
    Perks_SlotKey(playerid, 0, s1, sizeof s1);
    Perks_SlotKey(playerid, 1, s2, sizeof s2);
    Perks_SlotKey(playerid, 2, s3, sizeof s3);

    mysql_format(Connection, query, sizeof query,
        "INSERT INTO `perk_progress` (`cycle_id`, `user_id`, `kills`, `captures`, `hourly_events`, `slot1`, `slot2`, `slot3`) \
         VALUES (%d, %d, %d, %d, %d, '%e', '%e', '%e') ON DUPLICATE KEY UPDATE \
         `kills` = VALUES(`kills`), `captures` = VALUES(`captures`), `hourly_events` = VALUES(`hourly_events`), \
         `slot1` = VALUES(`slot1`), `slot2` = VALUES(`slot2`), `slot3` = VALUES(`slot3`)",
        gPerksCycleId, Player[playerid][ID],
        PerkProgress[playerid][PERK_UNLOCK_KILLS], PerkProgress[playerid][PERK_UNLOCK_CAPTURES],
        PerkProgress[playerid][PERK_UNLOCK_EVENTS], s1, s2, s3);
    mysql_tquery(Connection, query, "", "");
    return 1;
}

stock Perks_Msg(playerid, const text[])
{
    new line[176];
    format(line, sizeof line, "[PERKS] {FFFFFF}%s", text);
    SendClientMessage(playerid, COLOR_PERKS, line);
    return 1;
}

stock Perks_LoadPlayer(playerid)
{
    Perks_ResetPlayer(playerid);

    if (!gPerksReady || !Player[playerid][Logged] || Player[playerid][ID] <= 0)
        return 0;

    new serial = ++PerkLoadSerial[playerid];
    new cycle = gPerksCycleId;
    new accountid = Player[playerid][ID];
    new query[256];

    yield 1;
    mysql_format(Connection, query, sizeof query,
        "SELECT `kills`, `captures`, `hourly_events`, `slot1`, `slot2`, `slot3` FROM `perk_progress` \
         WHERE `cycle_id` = %d AND `user_id` = %d LIMIT 1",
        cycle, accountid);
    await mysql_aquery(Connection, query);
    if (PerkLoadSerial[playerid] != serial || !IsPlayerConnected(playerid) || gPerksCycleId != cycle)
        return 1;

    new slotKeys[PERK_SLOTS][32];
    if (cache_num_rows())
    {
        cache_get_value_name_int(0, "kills", PerkProgress[playerid][PERK_UNLOCK_KILLS]);
        cache_get_value_name_int(0, "captures", PerkProgress[playerid][PERK_UNLOCK_CAPTURES]);
        cache_get_value_name_int(0, "hourly_events", PerkProgress[playerid][PERK_UNLOCK_EVENTS]);
        cache_get_value_name(0, "slot1", slotKeys[0], 32);
        cache_get_value_name(0, "slot2", slotKeys[1], 32);
        cache_get_value_name(0, "slot3", slotKeys[2], 32);
    }

    mysql_format(Connection, query, sizeof query,
        "SELECT `perk_key` FROM `perk_unlocks` WHERE `cycle_id` = %d AND `user_id` = %d",
        cycle, accountid);
    await mysql_aquery(Connection, query);
    if (PerkLoadSerial[playerid] != serial || !IsPlayerConnected(playerid) || gPerksCycleId != cycle)
        return 1;

    new rows = cache_num_rows();
    for (new r = 0; r < rows; r++)
    {
        new key[32];
        cache_get_value_name(r, "perk_key", key, sizeof key);
        new idx = Perks_IndexOfKey(key);
        if (idx != -1)
            PerkOwned[playerid] |= (1 << idx);
    }

    for (new s = 0; s < PERK_SLOTS; s++)
    {
        new idx = Perks_IndexOfKey(slotKeys[s]);
        if (idx != -1 && Perks_IsOwned(playerid, idx) && Perks_IsBuyable(idx))
            PerkSlot[playerid][s] = idx;
    }

    PerkPlayerLoaded[playerid] = true;
    CefPerks_Refresh(playerid);
    return 1;
}

/* ------------------------------------------------------------------ */
/*  Progress                                                           */
/* ------------------------------------------------------------------ */

stock Perks_AddProgress(playerid, type, amount = 1)
{
    if (!IsPlayerConnected(playerid) || !PerkPlayerLoaded[playerid] || !Perks_IsEnabled())
        return 0;
    if (type <= PERK_UNLOCK_NONE || type >= PERK_UNLOCK_TYPES || amount <= 0)
        return 0;

    new before = PerkProgress[playerid][type];
    new after = before + amount;
    PerkProgress[playerid][type] = after;
    Perks_SaveProgress(playerid);

    new line[160];
    for (new i = 0; i < PERK_COUNT; i++)
    {
        if (!Perks_IsBuyable(i) || PerkDefs[i][PerkUnlockType] != type || Perks_IsOwned(playerid, i))
            continue;
        new needed = PerkDefs[i][PerkUnlockAmount];
        if (before < needed && after >= needed)
        {
            format(line, sizeof line, "Perk disponible: {E0B341}%s{FFFFFF}. Compralo en /perks por $%d.",
                   PerkDefs[i][PerkName], PerkDefs[i][PerkPrice]);
            Perks_Msg(playerid, line);
        }
    }

    CefPerks_Refresh(playerid);
    return 1;
}

stock Perks_OnCombatKill(killerid, victimid, weapon)
{
    Perks_AddProgress(killerid, PERK_UNLOCK_KILLS, 1);
    Perks_ApplyKillEffects(killerid, victimid, weapon);
    return 1;
}

stock Perks_OnCapture(playerid)
{
    return Perks_AddProgress(playerid, PERK_UNLOCK_CAPTURES, 1);
}

hook OnSeasonEventReward(playerid, kind)
{
    if (kind != PERK_SEASON_KIND_CANON)
        Perks_AddProgress(playerid, PERK_UNLOCK_EVENTS, 1);
    return 1;
}

hook OnSeasonCanonWon(clanid)
{
    #pragma unused clanid
    Perks_StartNewCycle(true);
    return 1;
}

// A new season starts a clean perk cycle; closing it strips any effect still applied.
hook OnSeasonStateChanged(seasonid, bool:active)
{
    #pragma unused seasonid
    if (active)
    {
        Perks_StartNewCycle(false);
        return 1;
    }

    gPerksCanonLock = false;
    foreach (new i : Player)
    {
        Perks_ResetEffects(i);
        if (GetPlayerMaxHealth(i) > 100.0)
        {
            new Float:hp;
            GetPlayerHealth(i, hp);
            SetPlayerMaxHealth(i, 100.0);
            if (hp > 100.0)
                SetPlayerHealth(i, 100.0);
        }
        if (CefPerks_IsUiActive(i))
            CefPerks_Hide(i);
    }
    return 1;
}

hook OnSeasonCanonRunning(running)
{
    new bool:lock = running != 0;
    if (gPerksCanonLock == lock)
        return 1;
    gPerksCanonLock = lock;
    if (lock)
    {
        foreach (new i : Player)
        {
            if (PerkPlayerLoaded[i])
                Perks_Msg(i, "Evento canonico en curso: tus perks quedan bloqueadas hasta que termine.");
        }
    }
    CefPerks_RefreshAll();
    return 1;
}

/* ------------------------------------------------------------------ */
/*  Purchase and loadout                                               */
/* ------------------------------------------------------------------ */

// 1 ok, 0 invalid, -1 requirement missing, -2 already owned, -3 not enough money.
stock Perks_Buy(playerid, perk)
{
    if (!PerkPlayerLoaded[playerid] || !Perks_IsEnabled() || perk < 0 || perk >= PERK_COUNT || !Perks_IsBuyable(perk))
        return 0;
    if (Perks_IsOwned(playerid, perk))
        return -2;
    if (Perks_GetState(playerid, perk) != PERK_STATE_AVAILABLE)
        return -1;

    new price = PerkDefs[perk][PerkPrice];
    if (GetPlayerMoney(playerid) < price)
        return -3;

    if (price > 0)
        Economy_GiveMoney(playerid, -price);

    PerkOwned[playerid] |= (1 << perk);

    new query[256];
    mysql_format(Connection, query, sizeof query,
        "INSERT IGNORE INTO `perk_unlocks` (`cycle_id`, `user_id`, `perk_key`, `price_paid`) VALUES (%d, %d, '%e', %d)",
        gPerksCycleId, Player[playerid][ID], PerkKeys[perk], price);
    mysql_tquery(Connection, query, "", "");
    return 1;
}

stock Perks_GetSwapState(playerid, &secs)
{
    secs = 0;
    if (gPerksCanonLock)
        return PERK_SWAP_CANON;
    if (PerkSpawnAt[playerid] <= 0)
        return PERK_SWAP_CLOSED;

    new limit = PerkSpawnAt[playerid] + PERK_SWAP_WINDOW_SECS;
    if (PerkSwapHeld[playerid] && CefPerks_IsUiActive(playerid))
        limit = PerkSpawnAt[playerid] + PERK_SWAP_MAX_SECS;

    new now = gettime();
    if (now >= limit)
        return PERK_SWAP_CLOSED;
    secs = limit - now;
    return PERK_SWAP_OK;
}

// Called when the panel opens: keeps the spawn window alive while the panel stays open.
stock Perks_HoldSwapWindow(playerid)
{
    new secs;
    if (Perks_GetSwapState(playerid, secs) == PERK_SWAP_OK)
        PerkSwapHeld[playerid] = true;
    return 1;
}

stock Perks_ReleaseSwapWindow(playerid)
{
    PerkSwapHeld[playerid] = false;
    return 1;
}

// 1 ok, 0 invalid, -1 swap blocked, -2 not owned.
stock Perks_SetSlot(playerid, slot, perk)
{
    if (!PerkPlayerLoaded[playerid] || !Perks_IsEnabled() || slot < 0 || slot >= PERK_SLOTS)
        return 0;
    if (perk < 0 || perk >= PERK_COUNT || !Perks_IsBuyable(perk))
        return 0;

    new secs;
    if (Perks_GetSwapState(playerid, secs) != PERK_SWAP_OK)
        return -1;
    if (!Perks_IsOwned(playerid, perk))
        return -2;

    for (new s = 0; s < PERK_SLOTS; s++)
    {
        if (PerkSlot[playerid][s] == perk)
            PerkSlot[playerid][s] = -1;
    }
    PerkSlot[playerid][slot] = perk;
    Perks_SaveProgress(playerid);
    Perks_OnEquipped(playerid, perk);
    return 1;
}

stock Perks_ClearSlot(playerid, slot)
{
    if (!PerkPlayerLoaded[playerid] || slot < 0 || slot >= PERK_SLOTS)
        return 0;

    new secs;
    if (Perks_GetSwapState(playerid, secs) != PERK_SWAP_OK)
        return -1;

    PerkSlot[playerid][slot] = -1;
    Perks_SaveProgress(playerid);
    return 1;
}

/* ------------------------------------------------------------------ */
/*  Cycle                                                              */
/* ------------------------------------------------------------------ */

stock Perks_StartNewCycle(bool:fromCanon)
{
    if (!gPerksReady)
        return 0;

    new oldCycle = gPerksCycleId;
    gPerksReady = false;

    foreach (new i : Player)
    {
        PerkLoadSerial[i]++;
        Perks_ResetPlayer(i);
    }

    new query[320];
    if (fromCanon)
    {
        mysql_format(Connection, query, sizeof query,
            "UPDATE `perk_cycles` SET `ended_at` = NOW(), `ended_by_event_id` = \
             (SELECT MAX(`id`) FROM `season_events` WHERE `kind` = 'canon' AND `status` = 'won') WHERE `id` = %d",
            oldCycle);
    }
    else
    {
        mysql_format(Connection, query, sizeof query,
            "UPDATE `perk_cycles` SET `ended_at` = NOW() WHERE `id` = %d", oldCycle);
    }
    mysql_tquery(Connection, query, "", "");

    yield 1;
    await mysql_aquery(Connection, "INSERT INTO `perk_cycles` (`started_at`) VALUES (NOW())");
    gPerksCycleId = cache_insert_id();
    gPerksReady = true;

    foreach (new i : Player)
    {
        if (Player[i][Logged] && Player[i][ID] > 0)
        {
            PerkPlayerLoaded[i] = true;
            if (fromCanon)
                Perks_Msg(i, "Nuevo ciclo canonico: todas las perks se reiniciaron. Vuelve a farmearlas con kills, capturas y eventos.");
            else
                Perks_Msg(i, "Las perks se reiniciaron. Farmealas con kills, capturas y eventos y compralas en /perks.");
        }
    }

    printf("[perks] cycle %d closed, cycle %d started", oldCycle, gPerksCycleId);
    CefPerks_RefreshAll();
    return 1;
}

/* ------------------------------------------------------------------ */
/*  Hooks                                                              */
/* ------------------------------------------------------------------ */

hook OnPlayerConnect(playerid)
{
    PerkLoadSerial[playerid]++;
    Perks_ResetPlayer(playerid);
    PerkSpawnAt[playerid] = 0;
    PerkSwapHeld[playerid] = false;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    PerkLoadSerial[playerid]++;
    Perks_ResetPlayer(playerid);
    PerkSpawnAt[playerid] = 0;
    PerkSwapHeld[playerid] = false;
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    PerkSpawnAt[playerid] = gettime();
    PerkSwapHeld[playerid] = false;

    if (PerkPlayerLoaded[playerid] && PerkOwned[playerid] != 0 && !gPerksCanonLock && Perks_IsEnabled())
    {
        new line[128];
        format(line, sizeof line, "Tienes %d segundos para cambiar tus perks con /perks.", PERK_SWAP_WINDOW_SECS);
        Perks_Msg(playerid, line);
    }
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    #pragma unused killerid, reason
    PerkSpawnAt[playerid] = 0;
    PerkSwapHeld[playerid] = false;
    return 1;
}

/* ------------------------------------------------------------------ */
/*  Staff commands                                                     */
/* ------------------------------------------------------------------ */

CMD:tperksreset(playerid, params[])
{
    #pragma unused params
    if (Player[playerid][AdminLevel] < 3)
        return 0;
    if (!gPerksReady)
        return SendWZMessage(playerid, COLOR_CRIMSON, "El sistema de perks todavia no esta listo.");

    Perks_StartNewCycle(false);
    SendWZMessage(playerid, COLOR_GREEN, "Ciclo de perks reiniciado.");
    return 1;
}

CMD:tperkgive(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3)
        return 0;

    new targetid, key[32];
    if (sscanf(params, "us[32]", targetid, key))
        return SendWZMessage(playerid, COLOR_CRIMSON, "Uso: /tperkgive <id> <key> (ej. punisher, cali, wolverine)");
    if (targetid == INVALID_PLAYER_ID || !IsPlayerConnected(targetid) || !PerkPlayerLoaded[targetid])
        return SendWZMessage(playerid, COLOR_CRIMSON, "Jugador no conectado o sin perks cargadas.");

    new perk = Perks_IndexOfKey(key);
    if (perk == -1 || !Perks_IsBuyable(perk))
        return SendWZMessage(playerid, COLOR_CRIMSON, "Perk inexistente o pasiva.");
    if (Perks_IsOwned(targetid, perk))
        return SendWZMessage(playerid, COLOR_CRIMSON, "Ese jugador ya tiene esa perk.");

    PerkOwned[targetid] |= (1 << perk);
    new query[256];
    mysql_format(Connection, query, sizeof query,
        "INSERT IGNORE INTO `perk_unlocks` (`cycle_id`, `user_id`, `perk_key`, `price_paid`) VALUES (%d, %d, '%e', 0)",
        gPerksCycleId, Player[targetid][ID], PerkKeys[perk]);
    mysql_tquery(Connection, query, "", "");

    new line[128];
    format(line, sizeof line, "Un administrador te dio la perk %s.", PerkDefs[perk][PerkName]);
    Perks_Msg(targetid, line);
    format(line, sizeof line, "Perk %s entregada.", PerkDefs[perk][PerkName]);
    SendWZMessage(playerid, COLOR_GREEN, line);
    CefPerks_Refresh(targetid);
    return 1;
}
