// ---------------------------------------------------------------------------
// Custom weapons per clan.
//
// A custom weapon is a normal GTA weapon underneath (e.g. the M4, id 31): sync,
// open.mp, weapon-config and the anticheat keep seeing the base weapon. On top:
//   * Looks: the model is a SA-MP custom object (AddSimpleModel, auto-downloaded
//     by 0.3.DL like the clan skins) attached to the hand of whoever holds it.
//     warzone.asi stops drawing GTA's own model for every base weapon that has a
//     variant (WZ-UI command 2), so players holding that base weapon without a
//     variant get the vanilla model attached the same way.
//   * Damage: scaled per variant (damage_mult).
//   * Handling: clip size, fire rate, accuracy and dynamic spread ("bloom") are
//     decided by the shooter's game, so the server sends the variant's values to
//     the holder's warzone.asi (WZ-UI command 3), which rewrites GTA's weapon table
//     locally while the variant is in hand. weapon-config's fire-rate check is
//     relaxed for bases that have faster variants.
//   * HUD icon: the variant's .txd carries the mod's icon as "wzicon"
//     (prepare_weapon.py); the server sends the table base weapon -> TXD CRC32
//     (column txd_crc, WZ-UI command 10) before any give, and warzone.asi draws
//     that icon instead of GTA's whenever the base weapon is in hand.
//   * Virtual slot: up to CW_MAX_PER_SLOT weapons per GTA slot (e.g. two rifles
//     on the M4/AK slot). GTA holds one; the others wait here with their ammo.
//     Q/E step through them in a fixed order before moving to the next slot:
//     the server owns the order (CwHandPos, sent with the extras in WZ-UI command
//     4) and warzone.asi asks for rotations / slot entries with RPC
//     WZ_WEAPON_CYCLE_RPC. The middle mouse button and /cambiararma also work.
//     How-to: .claude/skills/wz-custom-weapons/SKILL.md.
//
// Data: table `clan_weapons` (created in connection.pwn). One row per variant:
//   clan_id, name (models/<name>.dff/.txd), nickname, base_weapon,
//   hand offsets/rotation/scale (tune in game with /cwedit), damage_mult,
//   clip_size (0 = keep), fire_rate, accuracy (1.0 = keep), bloom_shot,
//   bloom_move, bloom_max, bloom_recover (bloom_max 0 = no dynamic spread).
// A clan's default variant for a base weapon is its lowest id; other variants
// are handed out with CustomWeapons_GiveExtra (/cwdar for admins).
// New rows need a server restart (models are registered at boot).
// ---------------------------------------------------------------------------

#include <pp-hooks>

#define MAX_CUSTOM_WEAPONS          (64)
// Attached-object slot for the weapon in the hand (0-4: weapons on the body, class).
#define CW_HAND_SLOT                (9)
#define CW_HAND_BONE                (6)     // right hand
// AddSimpleModel needs an existing object as base (collision, LOD); unused when attached.
#define CW_BASE_OBJECT              (19379)
#define CW_MAX_HIDDEN_MODELS        (8)
#define WZ_UI_CMD_HIDE_WEAPONS      (2)
#define WZ_UI_CMD_WEAPON_STATS      (3)
#define WZ_UI_CMD_WEAPON_EXTRAS     (4)
#define WZ_UI_CMD_WEAPON_ICON       (10)
// warzone.asi -> server: u8 version (1), u8 action:
//   1 / 2  rotate the weapon in hand to the next / previous one of its slot;
//   (all actions may end with u32 ammo: the client's own total of the weapon the
//   action is about; we keep the lower of it and ours, which lags behind the last
//   shots, so rotating right after firing does not store extra rounds)
//   5      fresh magazine: the weapon in hand holds more rounds than its variant's
//          clip (loaded under another table); only right after a weapon change
//   3 / 4  Q/E is about to enter `slot` (+ u8 slot) from the left (E) / right (Q)
//          and its weapon is not the first / last of its rotation: rotate it out
//          of sight to that end and arm it (the server does the switch, so the
//          wrong weapon is never shown).
const WZ_WEAPON_CYCLE_RPC = 225;
#define WZ_WEAPON_CYCLE_VERSION     (1)
// The first time a client uses a custom model it may not be loaded yet and the
// attached object stays invisible; attach it once more after this delay.
#define CW_REATTACH_DELAY_MS        (1200)

// Virtual slot: weapons carried per GTA slot (1 in GTA + the rest stored here).
#define CW_MAX_PER_SLOT             (3)
#define CW_MAX_CARRY                (6)
#define CW_SWITCH_KEY               (KEY_LOOK_BEHIND)   // middle mouse button on foot
#define CW_SWITCH_COOLDOWN_MS       (200)
// CwActiveVariant value meaning "no explicit choice: use the clan default".
#define CW_NO_OVERRIDE              (-2)

enum E_CUSTOM_WEAPON
{
    CW_RowID,
    CW_ClanID,
    CW_BaseWeapon,
    CW_ModelID,
    CW_Nickname[32],
    Float:CW_OffX,
    Float:CW_OffY,
    Float:CW_OffZ,
    Float:CW_RotX,
    Float:CW_RotY,
    Float:CW_RotZ,
    Float:CW_Scale,
    Float:CW_DamageMult,
    CW_Clip,
    Float:CW_FireRate,
    Float:CW_Accuracy,
    Float:CW_BloomShot,
    Float:CW_BloomMove,
    Float:CW_BloomMax,
    Float:CW_BloomRecover,
    CW_TxdCrc                   // CRC32 of <name>.txd (0 = unknown: HUD keeps GTA's icon)
}

new CustomWeapons[MAX_CUSTOM_WEAPONS][E_CUSTOM_WEAPON];
new CustomWeaponCount = 0;

// GTA model ids warzone.asi must stop drawing in hands (vanilla model of each base weapon with a variant).
new CwHiddenModels[CW_MAX_HIDDEN_MODELS];
new CwHiddenCount = 0;

// What is attached in CW_HAND_SLOT right now (0 = nothing) and for which variant (-1 = vanilla).
new CwHandModel[MAX_PLAYERS];
new CwHandVariant[MAX_PLAYERS];
new CwLastWeapon[MAX_PLAYERS];
new PLAYER_STATE:CwLastState[MAX_PLAYERS];
new CwReattachAt[MAX_PLAYERS];
// Variant whose stats the player's warzone.asi has applied (-1 = none).
new CwStatsVariant[MAX_PLAYERS];
// HUD icon table last sent to the player's warzone.asi: variant per base weapon
// 22..38 (-1 = GTA's icon). CwIconKnown = false: nothing sent on this connection yet.
#define CW_ICON_FIRST_WEAPON        (22)
#define CW_ICON_WEAPONS             (17)
new CwIconSent[MAX_PLAYERS][CW_ICON_WEAPONS];
new bool:CwIconKnown[MAX_PLAYERS];

// Variant chosen for the weapon in each GTA slot (-1 = vanilla, CW_NO_OVERRIDE = clan default).
new CwActiveVariant[MAX_PLAYERS][13];

enum E_CW_CARRY
{
    CC_Weapon,      // 0 = empty
    CC_Variant,     // -1 = vanilla
    CC_Ammo
}
new CwCarry[MAX_PLAYERS][CW_MAX_CARRY][E_CW_CARRY];
new CwLastSwitch[MAX_PLAYERS];
// Position of the weapon in GTA within its slot's rotation (0 = first .. stored count).
// Sent to warzone.asi with the extras so Q/E know where they are.
new CwHandPos[MAX_PLAYERS][13];
// Variant whose clip size GTA's table had when the weapon in each slot last got a
// fresh magazine (-1 vanilla, CW_LOADED_UNKNOWN = given by someone else, e.g. the
// class loadout before our stats arrived). GTA keeps the loaded rounds inside the
// weapon, so a weapon loaded under another table shows the wrong magazine (50 on a
// 30-round M4) until its first reload.
#define CW_LOADED_UNKNOWN           (-3)
new CwSlotLoaded[MAX_PLAYERS][13];
// When the weapon in hand last changed (action 5 is only honoured right after).
new CwHandChangedAt[MAX_PLAYERS];
#define CW_FRESH_WINDOW_MS          (2000)
// Reconcile: the stored weapons only make sense while GTA holds one of their slot.
// When that slot is empty (out of ammo, /quitararma, a ResetPlayerWeapons from the
// class loadout, a give that raced a death...) the next stored weapon is given,
// instead of staying invisible. Checked every CW_RECONCILE_MS, never right after
// one of our own gives (the server's copy of the slots needs a moment).
#define CW_RECONCILE_MS             (1000)
#define CW_GIVE_GRACE_MS            (1500)
new CwReconcileAt[MAX_PLAYERS];
new CwGraceUntil[MAX_PLAYERS];

// ---------------------------------------------------------------------------
// Boot: register models
// ---------------------------------------------------------------------------

stock CustomWeapons_RegisterModels()
{
    mysql_tquery(Connection,
        "UPDATE `clan_weapons` SET `model_id` = -2000 - `id` WHERE `model_id` IS NULL", "", "");
    mysql_tquery(Connection,
        "SELECT `id`, `clan_id`, `name`, `nickname`, `base_weapon`, `model_id`, \
         `off_x`, `off_y`, `off_z`, `rot_x`, `rot_y`, `rot_z`, `scale`, `damage_mult`, \
         `clip_size`, `fire_rate`, `accuracy`, `bloom_shot`, `bloom_move`, `bloom_max`, `bloom_recover`, `txd_crc` \
         FROM `clan_weapons` WHERE `model_id` IS NOT NULL ORDER BY `id`",
        "CustomWeapons_OnLoaded", "");
    return 1;
}

forward CustomWeapons_OnLoaded();
public CustomWeapons_OnLoaded()
{
    new rows = cache_num_rows();
    new name[32], dff[40], txd[40];
    new idx;

    CustomWeaponCount = 0;
    CwHiddenCount = 0;

    for (new i = 0; i < rows; i++)
    {
        if (CustomWeaponCount >= MAX_CUSTOM_WEAPONS)
        {
            printf("[custom_weapons] limit reached (%d)", MAX_CUSTOM_WEAPONS);
            break;
        }

        idx = CustomWeaponCount;
        cache_get_value_name_int(i, "id", CustomWeapons[idx][CW_RowID]);
        cache_get_value_name_int(i, "clan_id", CustomWeapons[idx][CW_ClanID]);
        cache_get_value_name(i, "name", name);
        cache_get_value_name(i, "nickname", CustomWeapons[idx][CW_Nickname], 32);
        cache_get_value_name_int(i, "base_weapon", CustomWeapons[idx][CW_BaseWeapon]);
        cache_get_value_name_int(i, "model_id", CustomWeapons[idx][CW_ModelID]);
        cache_get_value_name_float(i, "off_x", CustomWeapons[idx][CW_OffX]);
        cache_get_value_name_float(i, "off_y", CustomWeapons[idx][CW_OffY]);
        cache_get_value_name_float(i, "off_z", CustomWeapons[idx][CW_OffZ]);
        cache_get_value_name_float(i, "rot_x", CustomWeapons[idx][CW_RotX]);
        cache_get_value_name_float(i, "rot_y", CustomWeapons[idx][CW_RotY]);
        cache_get_value_name_float(i, "rot_z", CustomWeapons[idx][CW_RotZ]);
        cache_get_value_name_float(i, "scale", CustomWeapons[idx][CW_Scale]);
        cache_get_value_name_float(i, "damage_mult", CustomWeapons[idx][CW_DamageMult]);
        cache_get_value_name_int(i, "clip_size", CustomWeapons[idx][CW_Clip]);
        cache_get_value_name_float(i, "fire_rate", CustomWeapons[idx][CW_FireRate]);
        cache_get_value_name_float(i, "accuracy", CustomWeapons[idx][CW_Accuracy]);
        cache_get_value_name_float(i, "bloom_shot", CustomWeapons[idx][CW_BloomShot]);
        cache_get_value_name_float(i, "bloom_move", CustomWeapons[idx][CW_BloomMove]);
        cache_get_value_name_float(i, "bloom_max", CustomWeapons[idx][CW_BloomMax]);
        cache_get_value_name_float(i, "bloom_recover", CustomWeapons[idx][CW_BloomRecover]);
        new crc[12], bool:crcNull;
        cache_is_value_name_null(i, "txd_crc", crcNull);
        crc[0] = '\0';
        if (!crcNull)
            cache_get_value_name(i, "txd_crc", crc);
        CustomWeapons[idx][CW_TxdCrc] = CustomVehicles_ParseHex(crc);

        new modelid = CustomWeapons[idx][CW_ModelID];
        new base = CustomWeapons[idx][CW_BaseWeapon];
        if (modelid > -1000 || modelid < -30000 || base < 22 || base > 38)
        {
            printf("[custom_weapons] skipping row %d: model %d / base weapon %d out of range",
                CustomWeapons[idx][CW_RowID], modelid, base);
            continue;
        }

        format(dff, sizeof dff, "%s.dff", name);
        format(txd, sizeof txd, "%s.txd", name);
        if (!AddSimpleModel(-1, CW_BASE_OBJECT, modelid, dff, txd))
        {
            printf("[custom_weapons] failed to register %d (%s)", modelid, name);
            continue;
        }

        CustomWeaponCount++;
        CustomWeapons_AddHidden(GetWeaponModel(base));
    }

    CustomWeapons_RelaxShootRates();
    printf("[custom_weapons] registered %d models, hiding %d vanilla held models",
        CustomWeaponCount, CwHiddenCount);
    return 1;
}

stock CustomWeapons_AddHidden(model)
{
    if (model <= 0)
        return 0;
    for (new i = 0; i < CwHiddenCount; i++)
    {
        if (CwHiddenModels[i] == model)
            return 0;
    }
    if (CwHiddenCount >= CW_MAX_HIDDEN_MODELS)
        return 0;
    CwHiddenModels[CwHiddenCount++] = model;
    return 1;
}

// weapon-config rejects shots fired faster than the base weapon allows. A faster
// variant would look like rapid fire, so lower the limit to the fastest variant.
stock CustomWeapons_RelaxShootRates()
{
    for (new base = 22; base <= 38; base++)
    {
        new Float:fastest = 1.0;
        for (new i = 0; i < CustomWeaponCount; i++)
        {
            if (CustomWeapons[i][CW_BaseWeapon] == base && CustomWeapons[i][CW_FireRate] > fastest)
                fastest = CustomWeapons[i][CW_FireRate];
        }
        if (fastest > 1.0)
        {
            new rate = floatround(float(GetWeaponShootRate(WEAPON:base)) / fastest, floatround_floor);
            SetWeaponShootRate(WEAPON:base, rate);
            printf("[custom_weapons] weapon %d: max shoot rate %d ms (variant x%.2f)", base, rate, fastest);
        }
    }
    return 1;
}

// ---------------------------------------------------------------------------
// Lookups
// ---------------------------------------------------------------------------

stock CustomWeapons_SlotOf(weaponid)
{
    if (weaponid <= 0 || weaponid > 46)
        return -1;
    return _:GetWeaponSlot(WEAPON:weaponid);
}

// Base weapons with at least one variant have their GTA model hidden by warzone.asi.
stock CustomWeapons_IsManagedWeapon(weaponid)
{
    if (CwHiddenCount == 0)
        return 0;
    new model = GetWeaponModel(weaponid);
    for (new i = 0; i < CwHiddenCount; i++)
    {
        if (CwHiddenModels[i] == model)
            return 1;
    }
    return 0;
}

stock CustomWeapons_IndexByRow(rowid)
{
    for (new i = 0; i < CustomWeaponCount; i++)
    {
        if (CustomWeapons[i][CW_RowID] == rowid)
            return i;
    }
    return -1;
}

// The clan's default variant for weaponid (lowest id), or -1.
stock CustomWeapons_ClanDefault(playerid, weaponid)
{
    new clanid = PlayerClan[playerid][ClanID];
    if (clanid <= 0)
        return -1;
    for (new i = 0; i < CustomWeaponCount; i++)
    {
        if (CustomWeapons[i][CW_ClanID] == clanid && CustomWeapons[i][CW_BaseWeapon] == weaponid)
            return i;
    }
    return -1;
}

// Index of the variant this player uses for weaponid, or -1 (vanilla).
stock CustomWeapons_VariantFor(playerid, weaponid)
{
    new slot = CustomWeapons_SlotOf(weaponid);
    if (slot >= 0)
    {
        new chosen = CwActiveVariant[playerid][slot];
        if (chosen == -1)
            return -1;
        if (chosen >= 0 && chosen < CustomWeaponCount && CustomWeapons[chosen][CW_BaseWeapon] == weaponid)
            return chosen;
    }
    return CustomWeapons_ClanDefault(playerid, weaponid);
}

// CRC32 of the TXD of the variant this player uses for weaponid, whose icon the WZ HUD draws
// (cef/webviews/ui/public/weapons/custom/<CRC>.png); 0 = vanilla or no icon of its own.
stock CustomWeapons_HudIconCrc(playerid, weaponid)
{
    new v = CustomWeapons_VariantFor(playerid, weaponid);
    return (v >= 0) ? CustomWeapons[v][CW_TxdCrc] : 0;
}

// Model to show for weaponid on this player (hand or body): the variant or the vanilla model.
stock CustomWeapons_ModelFor(playerid, weaponid)
{
    new v = CustomWeapons_VariantFor(playerid, weaponid);
    return (v >= 0) ? CustomWeapons[v][CW_ModelID] : GetWeaponModel(weaponid);
}

// Display name: the variant nickname or GTA's weapon name.
stock CustomWeapons_DisplayName(weaponid, variant, dest[], len)
{
    if (variant >= 0 && variant < CustomWeaponCount)
        format(dest, len, "%s", CustomWeapons[variant][CW_Nickname]);
    else
        GetWeaponName(WEAPON:weaponid, dest, len);
    return 1;
}

// Name for messages/kill logs: the variant nickname, or "" when the player has none.
stock CustomWeapons_GetName(playerid, weaponid, dest[], len)
{
    new v = CustomWeapons_VariantFor(playerid, weaponid);
    if (v < 0)
    {
        if (len > 0)
            dest[0] = '\0';
        return 0;
    }
    format(dest, len, "%s", CustomWeapons[v][CW_Nickname]);
    return 1;
}

stock CustomWeapons_HasStats(v)
{
    if (v < 0)
        return 0;
    return (CustomWeapons[v][CW_Clip] > 0
        || floatabs(CustomWeapons[v][CW_FireRate] - 1.0) > 0.001
        || floatabs(CustomWeapons[v][CW_Accuracy] - 1.0) > 0.001
        || CustomWeapons[v][CW_BloomMax] > 0.0);
}

// ---------------------------------------------------------------------------
// warzone.asi messages (WZ-UI v1, see launcher_auth.pwn)
// ---------------------------------------------------------------------------

stock CustomWeapons_SendHiddenModels(playerid)
{
    new BitStream:bs = BS_New();
    BS_WriteValue(bs,
        PR_UINT8, WZ_UI_VERSION,
        PR_UINT8, WZ_UI_CMD_HIDE_WEAPONS,
        PR_UINT8, CwHiddenCount
    );
    // Model ids as two bytes, low first (explicit so RakNet's endianness never matters).
    for (new i = 0; i < CwHiddenCount; i++)
    {
        BS_WriteValue(bs,
            PR_UINT8, CwHiddenModels[i] & 0xFF,
            PR_UINT8, (CwHiddenModels[i] >> 8) & 0xFF
        );
    }
    PR_SendRPC(bs, playerid, WZ_UI_RPC);
    BS_Delete(bs);
    return 1;
}

stock CustomWeapons_WriteU16(BitStream:bs, value)
{
    if (value < 0)
        value = 0;
    if (value > 0xFFFF)
        value = 0xFFFF;
    BS_WriteValue(bs, PR_UINT8, value & 0xFF, PR_UINT8, (value >> 8) & 0xFF);
    return 1;
}

stock CustomWeapons_WriteMilli(BitStream:bs, Float:value)
{
    return CustomWeapons_WriteU16(bs, floatround(value * 1000.0));
}

// Command 3: stats of the variant in hand (v < 0 restores GTA's values).
// Payload: u8 base, u16 vanilla model, u16 clip, u16 x6 thousandths
// (fire_rate, accuracy, bloom_shot, bloom_move, bloom_max, bloom_recover).
stock CustomWeapons_SendStats(playerid, v)
{
    new BitStream:bs = BS_New();
    BS_WriteValue(bs, PR_UINT8, WZ_UI_VERSION, PR_UINT8, WZ_UI_CMD_WEAPON_STATS);
    if (v < 0)
    {
        BS_WriteValue(bs, PR_UINT8, 0);
    }
    else
    {
        new base = CustomWeapons[v][CW_BaseWeapon];
        BS_WriteValue(bs, PR_UINT8, base);
        CustomWeapons_WriteU16(bs, GetWeaponModel(base));
        CustomWeapons_WriteU16(bs, CustomWeapons[v][CW_Clip]);
        CustomWeapons_WriteMilli(bs, CustomWeapons[v][CW_FireRate]);
        CustomWeapons_WriteMilli(bs, CustomWeapons[v][CW_Accuracy]);
        CustomWeapons_WriteMilli(bs, CustomWeapons[v][CW_BloomShot]);
        CustomWeapons_WriteMilli(bs, CustomWeapons[v][CW_BloomMove]);
        CustomWeapons_WriteMilli(bs, CustomWeapons[v][CW_BloomMax]);
        CustomWeapons_WriteMilli(bs, CustomWeapons[v][CW_BloomRecover]);
    }
    PR_SendRPC(bs, playerid, WZ_UI_RPC);
    BS_Delete(bs);
    CwStatsVariant[playerid] = v;
    return 1;
}

// Command 10: HUD icons. The whole table at once, so warzone.asi already has the
// right icon (loaded) when GTA switches weapons and the vanilla one never shows.
// Payload: u8 count, then count x (u8 base weapon, u32 CRC32 of the variant's .txd,
// little endian). Bases not listed use GTA's icon. warzone.asi loads each TXD from
// the 0.3.DL cache and draws its "wzicon" texture (weapon_icons.rs).
stock CustomWeapons_IconFor(playerid, base)
{
    new v = CustomWeapons_VariantFor(playerid, base);
    if (v >= 0 && CustomWeapons[v][CW_TxdCrc] == 0)
        v = -1;
    return v;
}

// Sends the table if it changed (or was never sent on this connection). Call it
// whenever a variant may change, before giving the weapon.
stock CustomWeapons_SyncIcons(playerid)
{
    if (CustomWeaponCount == 0)
        return 0;
    new changed = !CwIconKnown[playerid], count = 0;
    new table[CW_ICON_WEAPONS];
    for (new i = 0; i < CW_ICON_WEAPONS; i++)
    {
        table[i] = CustomWeapons_IconFor(playerid, CW_ICON_FIRST_WEAPON + i);
        if (table[i] != CwIconSent[playerid][i])
            changed = 1;
        if (table[i] >= 0)
            count++;
    }
    if (!changed)
        return 0;

    new BitStream:bs = BS_New();
    BS_WriteValue(bs, PR_UINT8, WZ_UI_VERSION, PR_UINT8, WZ_UI_CMD_WEAPON_ICON, PR_UINT8, count);
    for (new i = 0; i < CW_ICON_WEAPONS; i++)
    {
        CwIconSent[playerid][i] = table[i];
        if (table[i] < 0)
            continue;
        new crc = CustomWeapons[table[i]][CW_TxdCrc];
        BS_WriteValue(bs,
            PR_UINT8, CW_ICON_FIRST_WEAPON + i,
            PR_UINT8, crc & 0xFF,
            PR_UINT8, (crc >>> 8) & 0xFF,
            PR_UINT8, (crc >>> 16) & 0xFF,
            PR_UINT8, (crc >>> 24) & 0xFF
        );
    }
    PR_SendRPC(bs, playerid, WZ_UI_RPC);
    BS_Delete(bs);
    CwIconKnown[playerid] = true;
    return 1;
}

// ---------------------------------------------------------------------------
// Hand attachment + stats
// ---------------------------------------------------------------------------

stock CustomWeapons_ClearHand(playerid)
{
    if (CwHandModel[playerid] != 0 && IsPlayerAttachedObjectSlotUsed(playerid, CW_HAND_SLOT))
        RemovePlayerAttachedObject(playerid, CW_HAND_SLOT);
    CwHandModel[playerid] = 0;
    CwHandVariant[playerid] = -1;
    CwReattachAt[playerid] = 0;
    return 1;
}

stock CustomWeapons_AttachHand(playerid, weaponid, bool:retry = true)
{
    new v = CustomWeapons_VariantFor(playerid, weaponid);
    if (v >= 0)
    {
        new Float:s = CustomWeapons[v][CW_Scale];
        if (s <= 0.0)
            s = 1.0;
        SetPlayerAttachedObject(playerid, CW_HAND_SLOT, CustomWeapons[v][CW_ModelID], CW_HAND_BONE,
            CustomWeapons[v][CW_OffX], CustomWeapons[v][CW_OffY], CustomWeapons[v][CW_OffZ],
            CustomWeapons[v][CW_RotX], CustomWeapons[v][CW_RotY], CustomWeapons[v][CW_RotZ],
            s, s, s);
        CwHandModel[playerid] = CustomWeapons[v][CW_ModelID];
    }
    else
    {
        // GTA's own model is hidden for this weapon, so draw the vanilla one ourselves.
        SetPlayerAttachedObject(playerid, CW_HAND_SLOT, GetWeaponModel(weaponid), CW_HAND_BONE);
        CwHandModel[playerid] = GetWeaponModel(weaponid);
    }
    CwHandVariant[playerid] = v;
    CwReattachAt[playerid] = retry ? (GetTickCount() + CW_REATTACH_DELAY_MS) : 0;
    return 1;
}

// Whether variant v is still in its GTA slot (not necessarily in hand).
stock CustomWeapons_StillCarried(playerid, v)
{
    new base = CustomWeapons[v][CW_BaseWeapon];
    new slot = CustomWeapons_SlotOf(base);
    if (slot < 0)
        return 0;
    new WEAPON:w, ammo;
    GetPlayerWeaponData(playerid, WEAPON_SLOT:slot, w, ammo);
    return _:w == base && ammo > 0 && CustomWeapons_VariantFor(playerid, base) == v;
}

stock CustomWeapons_Refresh(playerid)
{
    new weaponid = GetPlayerWeapon(playerid);
    new PLAYER_STATE:pstate = GetPlayerState(playerid);

    if (CwLastWeapon[playerid] != weaponid)
        CwHandChangedAt[playerid] = GetTickCount();

    CwLastWeapon[playerid] = weaponid;
    CwLastState[playerid] = pstate;

    if (pstate == PLAYER_STATE_ONFOOT && CustomWeapons_IsManagedWeapon(weaponid))
        CustomWeapons_AttachHand(playerid, weaponid);
    else
        CustomWeapons_ClearHand(playerid);

    // Stats follow the weapon in hand, also in vehicles (drive-by uses the same table).
    new v = -1;
    if (pstate == PLAYER_STATE_ONFOOT || pstate == PLAYER_STATE_PASSENGER)
        v = CustomWeapons_VariantFor(playerid, weaponid);
    if (!CustomWeapons_HasStats(v))
        v = -1;
    // Putting the variant away (other weapon, fists, a vehicle) keeps its stats
    // while it is still carried in its slot: GTA reloads the magazine when the
    // weapon is taken out again, and with the original table back it loaded 50
    // rounds and showed them for a moment before the fresh one arrived. The patch
    // only touches that base weapon, so the weapon in hand is not affected.
    if (v == -1 && CwStatsVariant[playerid] >= 0 && CustomWeapons_StillCarried(playerid, CwStatsVariant[playerid]))
        v = CwStatsVariant[playerid];
    if (v != CwStatsVariant[playerid])
        CustomWeapons_SendStats(playerid, v);

    // HUD icons (only sent when the table changed).
    CustomWeapons_SyncIcons(playerid);

    // Stats are in place (sent just above, or already): if this weapon's magazine
    // was loaded under another variant's table, give it a fresh one now. Only when
    // it differs, so switching away and back is not a free reload.
    new slot = CustomWeapons_SlotOf(weaponid);
    if (pstate == PLAYER_STATE_ONFOOT && slot >= 2 && slot <= 7)
    {
        new loaded = CwSlotLoaded[playerid][slot];
        new needs = (loaded != v) && ((v >= 0 && CustomWeapons[v][CW_Clip] > 0) || loaded >= 0);
        if (needs)
            CustomWeapons_FreshMagazine(playerid, weaponid);
        CwSlotLoaded[playerid][slot] = v;
    }
    return 1;
}

// ---------------------------------------------------------------------------
// Virtual slot
// ---------------------------------------------------------------------------

stock CustomWeapons_ClearCarry(playerid)
{
    new had = 0;
    for (new i = 0; i < CW_MAX_CARRY; i++)
    {
        if (CwCarry[playerid][i][CC_Weapon] != 0)
            had = 1;
        CwCarry[playerid][i][CC_Weapon] = 0;
    }
    for (new s = 0; s < 13; s++)
    {
        CwActiveVariant[playerid][s] = CW_NO_OVERRIDE;
        CwHandPos[playerid][s] = 0;
    }
    if (had && IsPlayerConnected(playerid))
        CustomWeapons_SendExtras(playerid);
    return 1;
}

// Command 4: how many extra weapons wait in each GTA slot (13 bytes), then the
// position of the weapon in hand within each slot's rotation (13 bytes), so the
// player's warzone.asi can route Q/E through them.
stock CustomWeapons_SendExtras(playerid)
{
    new BitStream:bs = BS_New();
    BS_WriteValue(bs, PR_UINT8, WZ_UI_VERSION, PR_UINT8, WZ_UI_CMD_WEAPON_EXTRAS);
    for (new s = 0; s < 13; s++)
        BS_WriteValue(bs, PR_UINT8, CustomWeapons_CarryCount(playerid, s));
    for (new s = 0; s < 13; s++)
    {
        new n = 1 + CustomWeapons_CarryCount(playerid, s);
        if (CwHandPos[playerid][s] >= n)
            CwHandPos[playerid][s] = 0;
        BS_WriteValue(bs, PR_UINT8, CwHandPos[playerid][s]);
    }
    PR_SendRPC(bs, playerid, WZ_UI_RPC);
    BS_Delete(bs);
    return 1;
}

stock CustomWeapons_CarryCount(playerid, slot)
{
    new n = 0;
    for (new i = 0; i < CW_MAX_CARRY; i++)
    {
        if (CwCarry[playerid][i][CC_Weapon] != 0 && CustomWeapons_SlotOf(CwCarry[playerid][i][CC_Weapon]) == slot)
            n++;
    }
    return n;
}

stock CustomWeapons_CarryStore(playerid, weaponid, variant, ammo)
{
    for (new i = 0; i < CW_MAX_CARRY; i++)
    {
        if (CwCarry[playerid][i][CC_Weapon] == 0)
        {
            CwCarry[playerid][i][CC_Weapon] = weaponid;
            CwCarry[playerid][i][CC_Variant] = variant;
            CwCarry[playerid][i][CC_Ammo] = ammo;
            return 1;
        }
    }
    return 0;
}

// Gives a weapon (variant index or -1 for vanilla). If the GTA slot is busy it is
// kept in the virtual slot instead (up to CW_MAX_PER_SLOT per slot). 1 = ok, 0 = full.
stock CustomWeapons_GiveExtra(playerid, weaponid, variant, ammo)
{
    new slot = CustomWeapons_SlotOf(weaponid);
    if (slot < 0 || ammo <= 0)
        return 0;
    if (variant >= 0 && (variant >= CustomWeaponCount || CustomWeapons[variant][CW_BaseWeapon] != weaponid))
        variant = -1;

    new WEAPON:cur, curAmmo;
    GetPlayerWeaponData(playerid, WEAPON_SLOT:slot, cur, curAmmo);
    CwGraceUntil[playerid] = GetTickCount() + CW_GIVE_GRACE_MS;
    if (_:cur == 0 || curAmmo <= 0)
    {
        CwActiveVariant[playerid][slot] = variant;
        CustomWeapons_SyncIcons(playerid);
        GivePlayerWeapon(playerid, WEAPON:weaponid, ammo);
        CwSlotLoaded[playerid][slot] = CW_LOADED_UNKNOWN;
        CwLastWeapon[playerid] = -1;
        printf("[custom_weapons] give p%d weapon %d variant %d ammo %d: in GTA (slot %d was empty)",
            playerid, weaponid, variant, ammo, slot);
        return 1;
    }
    if (1 + CustomWeapons_CarryCount(playerid, slot) >= CW_MAX_PER_SLOT)
    {
        printf("[custom_weapons] give p%d weapon %d: slot %d full (GTA has %d, %d stored)",
            playerid, weaponid, slot, _:cur, CustomWeapons_CarryCount(playerid, slot));
        return 0;
    }
    if (!CustomWeapons_CarryStore(playerid, weaponid, variant, ammo))
        return 0;
    CwHandPos[playerid][slot] = 0;
    CustomWeapons_SendExtras(playerid);
    printf("[custom_weapons] give p%d weapon %d variant %d ammo %d: stored (GTA slot %d has %d, %d stored)",
        playerid, weaponid, variant, ammo, slot, _:cur, CustomWeapons_CarryCount(playerid, slot));
    return 1;
}

// See CW_RECONCILE_MS. Gives the first stored weapon of every slot GTA has empty,
// keeping the weapon in hand.
stock CustomWeapons_Reconcile(playerid)
{
    new now = GetTickCount();
    if (now < CwGraceUntil[playerid])
        return 0;
    new PLAYER_STATE:pstate = GetPlayerState(playerid);
    if (pstate != PLAYER_STATE_ONFOOT && pstate != PLAYER_STATE_DRIVER && pstate != PLAYER_STATE_PASSENGER)
        return 0;
    new changed = 0;
    for (new slot = 2; slot <= 7; slot++)
    {
        if (CustomWeapons_CarryCount(playerid, slot) == 0)
            continue;
        new WEAPON:w, ammo;
        GetPlayerWeaponData(playerid, WEAPON_SLOT:slot, w, ammo);
        if (_:w != 0 && ammo > 0)
            continue;
        // Take the first stored weapon of this slot out of the list.
        for (new i = 0; i < CW_MAX_CARRY; i++)
        {
            new cw = CwCarry[playerid][i][CC_Weapon];
            if (cw == 0 || CustomWeapons_SlotOf(cw) != slot)
                continue;
            new variant = CwCarry[playerid][i][CC_Variant];
            new cammo = CwCarry[playerid][i][CC_Ammo];
            CwCarry[playerid][i][CC_Weapon] = 0;
            new hand = GetPlayerWeapon(playerid);
            CwActiveVariant[playerid][slot] = variant;
            CwSlotLoaded[playerid][slot] = CW_LOADED_UNKNOWN;
            CwHandPos[playerid][slot] = 0;
            CustomWeapons_SyncIcons(playerid);
            GivePlayerWeapon(playerid, WEAPON:cw, cammo);
            SetPlayerAmmo(playerid, WEAPON:cw, cammo);
            // GivePlayerWeapon arms it: give back what was in hand (fists included).
            SetPlayerArmedWeapon(playerid, WEAPON:hand);
            CwLastWeapon[playerid] = -1;
            printf("[custom_weapons] reconcile p%d: slot %d was empty in GTA (%d / %d), gave stored %d variant %d ammo %d",
                playerid, slot, _:w, ammo, cw, variant, cammo);
            changed = 1;
            break;
        }
    }
    if (changed)
    {
        CwGraceUntil[playerid] = now + CW_GIVE_GRACE_MS;
        CustomWeapons_SendExtras(playerid);
    }
    return changed;
}

// Gives weaponid again so GTA loads a fresh magazine from its (patched) table:
// another weapon of the slot first, then the weapon, then the exact ammo, and
// keep it in hand. Same packet, same frame: nothing is shown in between.
stock CustomWeapons_FreshMagazine(playerid, weaponid)
{
    new other = CustomWeapons_OtherInSlot(weaponid);
    new ammo = GetPlayerAmmo(playerid);
    if (other == 0 || ammo <= 0)
        return 0;
    CwGraceUntil[playerid] = GetTickCount() + CW_GIVE_GRACE_MS;
    GivePlayerWeapon(playerid, WEAPON:other, 1);
    GivePlayerWeapon(playerid, WEAPON:weaponid, ammo);
    SetPlayerAmmo(playerid, WEAPON:weaponid, ammo);
    SetPlayerArmedWeapon(playerid, WEAPON:weaponid);
    return 1;
}

// Another GTA weapon that uses the same slot as weaponid (0 if there is none).
stock CustomWeapons_OtherInSlot(weaponid)
{
    switch (weaponid)
    {
        case 22, 23: return 24;
        case 24: return 22;
        case 25, 26: return 27;
        case 27: return 25;
        case 28, 32: return 29;
        case 29: return 28;
        case 30: return 31;
        case 31: return 30;
        case 33: return 34;
        case 34: return 33;
        case 35, 36, 37: return 38;
        case 38: return 35;
    }
    return 0;
}

// Rotates a slot through the weapons stored for it: `weaponid` / `curAmmo` is what
// GTA has in that slot now. next: A, stored [B, C] -> B, stored [C, A]; back: A,
// stored [B, C] -> C, stored [A, B]. Gives the new weapon with its own ammo (GTA would
// add the old one's ammo when replacing a weapon of the same slot) and moves
// CwHandPos. Does not arm it. Returns the weapon now in the slot, or 0 if there
// was nothing stored for it.
stock CustomWeapons_RotateSlot(playerid, slot, weaponid, curAmmo, bool:fwd, &outAmmo = 0)
{
    new list[CW_MAX_PER_SLOT][E_CW_CARRY], n = 0;
    for (new i = 0; i < CW_MAX_CARRY; i++)
    {
        new w = CwCarry[playerid][i][CC_Weapon];
        if (w == 0 || CustomWeapons_SlotOf(w) != slot)
            continue;
        if (n < CW_MAX_PER_SLOT)
        {
            list[n][CC_Weapon] = w;
            list[n][CC_Variant] = CwCarry[playerid][i][CC_Variant];
            list[n][CC_Ammo] = CwCarry[playerid][i][CC_Ammo];
            n++;
        }
        CwCarry[playerid][i][CC_Weapon] = 0;
    }
    if (n == 0)
        return 0;

    new curVariant = CustomWeapons_VariantFor(playerid, weaponid);
    new pick = fwd ? 0 : (n - 1);
    new nextWeapon = list[pick][CC_Weapon];
    new nextVariant = list[pick][CC_Variant];
    new nextAmmo = list[pick][CC_Ammo];

    // Put the rest back in rotation order, with the one taken out at the right end.
    if (fwd)
    {
        for (new i = 1; i < n; i++)
            CustomWeapons_CarryStore(playerid, list[i][CC_Weapon], list[i][CC_Variant], list[i][CC_Ammo]);
        CustomWeapons_CarryStore(playerid, weaponid, curVariant, curAmmo);
    }
    else
    {
        CustomWeapons_CarryStore(playerid, weaponid, curVariant, curAmmo);
        for (new i = 0; i < n - 1; i++)
            CustomWeapons_CarryStore(playerid, list[i][CC_Weapon], list[i][CC_Variant], list[i][CC_Ammo]);
    }

    // Send the new variant's stats first (WZ-UI command 3 travels before the give):
    // warzone.asi patches GTA's table and the magazine is filled with the right
    // size. Trimming the loaded magazine afterwards from the asi froze the
    // player's input (tried and removed), so the order here is what fixes it.
    new statsV = CustomWeapons_HasStats(nextVariant) ? nextVariant : -1;
    if (statsV != CwStatsVariant[playerid])
        CustomWeapons_SendStats(playerid, statsV);
    // Same for the HUD icon of the weapon about to be given.
    CwActiveVariant[playerid][slot] = nextVariant;
    CustomWeapons_SyncIcons(playerid);

    // Giving a weapon of the same slot replaces the one in it. No RemovePlayerWeapon:
    // open.mp implements it by resetting and re-giving every weapon, which flashed
    // the fist / other icons in the HUD. GTA adds the replaced weapon's ammo, so
    // set the exact amount afterwards.
    // Two variants of the same GTA weapon (two M4s): GTA would keep the loaded
    // magazine as it is, so replace it with another weapon of the slot first and
    // then give it back (same packet, same frame): GTA loads a fresh magazine with
    // the new variant's clip size.
    if (nextWeapon == weaponid)
    {
        new other = CustomWeapons_OtherInSlot(nextWeapon);
        if (other != 0)
        {
            GivePlayerWeapon(playerid, WEAPON:other, 1);
            GivePlayerWeapon(playerid, WEAPON:nextWeapon, nextAmmo);
        }
    }
    else
        GivePlayerWeapon(playerid, WEAPON:nextWeapon, nextAmmo);
    SetPlayerAmmo(playerid, WEAPON:nextWeapon, nextAmmo);
    CwSlotLoaded[playerid][slot] = statsV;
    CwGraceUntil[playerid] = GetTickCount() + CW_GIVE_GRACE_MS;
    outAmmo = nextAmmo;

    new total = n + 1;
    CwHandPos[playerid][slot] = fwd
        ? (CwHandPos[playerid][slot] + 1) % total
        : (CwHandPos[playerid][slot] + total - 1) % total;
    return nextWeapon;
}

// Rotates the weapon in hand (Q/E, middle mouse button, /cambiararma).
stock CustomWeapons_Cycle(playerid, bool:fwd = true, clientAmmo = -1)
{
    if (GetPlayerState(playerid) != PLAYER_STATE_ONFOOT)
        return 0;
    new now = GetTickCount();
    if (now - CwLastSwitch[playerid] < CW_SWITCH_COOLDOWN_MS)
    {
        CustomWeapons_SendExtras(playerid); // the asi waits for an answer
        return 0;
    }

    new weaponid = GetPlayerWeapon(playerid);
    new slot = CustomWeapons_SlotOf(weaponid);
    if (slot < 0)
        return 0;
    new serverAmmo = GetPlayerAmmo(playerid);
    new curAmmo = serverAmmo;
    if (clientAmmo >= 0 && clientAmmo < curAmmo)
        curAmmo = clientAmmo;
    new givenAmmo = 0;
    new nextWeapon = CustomWeapons_RotateSlot(playerid, slot, weaponid, curAmmo, fwd, givenAmmo);
    printf("[custom_weapons] cycle p%d slot %d: weapon %d ammo server %d client %d -> stored %d, gave %d with %d",
        playerid, slot, weaponid, serverAmmo, clientAmmo, curAmmo, nextWeapon, givenAmmo);
    if (nextWeapon == 0)
        return 0;
    SetPlayerArmedWeapon(playerid, WEAPON:nextWeapon);
    CwLastSwitch[playerid] = now;
    CwLastWeapon[playerid] = -1;   // re-attach model and resend stats
    CustomWeapons_SendExtras(playerid);
    return 1;
}

// warzone.asi says the weapon in hand holds more rounds than its variant's clip.
stock CustomWeapons_FreshRequest(playerid)
{
    if (GetPlayerState(playerid) != PLAYER_STATE_ONFOOT)
        return 0;
    if (GetTickCount() - CwHandChangedAt[playerid] > CW_FRESH_WINDOW_MS)
        return 0;
    new weaponid = GetPlayerWeapon(playerid);
    new v = CustomWeapons_VariantFor(playerid, weaponid);
    if (v < 0 || CustomWeapons[v][CW_Clip] <= 0)
        return 0;
    CwHandChangedAt[playerid] = 0; // once per change
    CustomWeapons_FreshMagazine(playerid, weaponid);
    new slot = CustomWeapons_SlotOf(weaponid);
    if (slot >= 0)
        CwSlotLoaded[playerid][slot] = v;
    return 1;
}

// Q/E enters `slot` from the left (fromLeft, E) or the right (Q): rotate it so its
// first / last weapon is the one in GTA, then arm it.
stock CustomWeapons_EnterSlot(playerid, slot, bool:fromLeft, clientAmmo = -1)
{
    if (slot < 0 || slot > 12 || GetPlayerState(playerid) != PLAYER_STATE_ONFOOT)
        return CustomWeapons_SendExtras(playerid);
    new stored = CustomWeapons_CarryCount(playerid, slot);
    new WEAPON:w, ammo;
    GetPlayerWeaponData(playerid, WEAPON_SLOT:slot, w, ammo);
    if (stored == 0 || _:w == 0)
        return CustomWeapons_SendExtras(playerid);
    if (clientAmmo >= 0 && clientAmmo < ammo)
        ammo = clientAmmo;

    new total = stored + 1;
    new desired = fromLeft ? 0 : stored;
    new steps = (desired - CwHandPos[playerid][slot] + total) % total;
    new weaponid = _:w;
    for (new i = 0; i < steps; i++)
    {
        new nextAmmo = 0;
        new next = CustomWeapons_RotateSlot(playerid, slot, weaponid, ammo, true, nextAmmo);
        if (next == 0)
            break;
        weaponid = next;
        ammo = nextAmmo;
    }
    SetPlayerArmedWeapon(playerid, WEAPON:weaponid);
    CwLastWeapon[playerid] = -1;
    CwHandChangedAt[playerid] = GetTickCount();
    CustomWeapons_SendExtras(playerid);
    return 1;
}

// warzone.asi asks for a rotation when Q/E is pressed in a slot with extras.
// Never call stocks from inside a Pawn.RakNet handler (it corrupts the AMX stack,
// see launcher_auth.pwn): read the bytes and defer with a 0 ms timer.
ICustomRPC:WZ_WEAPON_CYCLE_RPC(playerid, BitStream:bs)
{
    new version = 0, action = 0, slot = 0, ammo = -1, unread = 0;
    BS_ReadUint8(bs, version);
    BS_ReadUint8(bs, action);
    if (version != WZ_WEAPON_CYCLE_VERSION || action < 1 || action > 5)
        return 1;
    if (action >= 3)
        BS_ReadUint8(bs, slot);
    BS_GetNumberOfUnreadBits(bs, unread);
    if (unread >= 32)
    {
        new b0 = 0, b1 = 0, b2 = 0, b3 = 0;
        BS_ReadUint8(bs, b0);
        BS_ReadUint8(bs, b1);
        BS_ReadUint8(bs, b2);
        BS_ReadUint8(bs, b3);
        ammo = b0 | (b1 << 8) | (b2 << 16) | (b3 << 24);
        if (ammo < 0)
            ammo = -1;
    }
    SetTimerEx("CustomWeapons_CycleDeferred", 0, false, "iiii", playerid, action, slot, ammo);
    return 1;
}

forward CustomWeapons_CycleDeferred(playerid, action, slot, ammo);
public CustomWeapons_CycleDeferred(playerid, action, slot, ammo)
{
    if (!IsPlayerConnected(playerid))
        return 1;
    if (action <= 2)
        CustomWeapons_Cycle(playerid, action == 1, ammo);
    else if (action <= 4)
        CustomWeapons_EnterSlot(playerid, slot, action == 3, ammo);
    else
        CustomWeapons_FreshRequest(playerid);
    return 1;
}

CMD:cambiararma(playerid, params[])
{
    #pragma unused params
    if (!CustomWeapons_Cycle(playerid))
        SendWZMessage(playerid, COLOR_CRIMSON, "No llevas otra arma para este lugar (o espera un momento).");
    return 1;
}

hook OnPlayerKeyStateChange(playerid, KEY:newkeys, KEY:oldkeys)
{
    if ((newkeys & CW_SWITCH_KEY) && !(oldkeys & CW_SWITCH_KEY))
        CustomWeapons_Cycle(playerid);
    return 1;
}

// Admin: /cwdar [jugador] [arma] [municion] [variante]
// variante = id de clan_weapons, 0 = arma normal, sin poner = la del clan.
CMD:cwdar(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes permisos para usar este comando.");

    new target, weaponid, ammo, rowid = -1;
    if (sscanf(params, "uiiI(-1)", target, weaponid, ammo, rowid))
        return SendWZMessage(playerid, COLOR_CRIMSON,
            "Uso: /cwdar [jugador] [arma] [municion] [variante: id, 0 = normal, vacio = la del clan]");
    if (target == INVALID_PLAYER_ID || !IsPlayerConnected(target))
        return SendWZMessage(playerid, COLOR_CRIMSON, "Jugador no conectado.");
    if (CustomWeapons_SlotOf(weaponid) < 2 || ammo <= 0)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Arma o municion invalida.");

    new variant;
    if (rowid == -1)
        variant = CustomWeapons_ClanDefault(target, weaponid);
    else if (rowid == 0)
        variant = -1;
    else
    {
        variant = CustomWeapons_IndexByRow(rowid);
        if (variant < 0 || CustomWeapons[variant][CW_BaseWeapon] != weaponid)
            return SendWZMessage(playerid, COLOR_CRIMSON, "Esa variante no existe para esa arma.");
    }

    if (!CustomWeapons_GiveExtra(target, weaponid, variant, ammo))
        return SendWZMessage(playerid, COLOR_CRIMSON, "Ya lleva el maximo de armas para ese lugar.");

    new label[32], msg[128];
    CustomWeapons_DisplayName(weaponid, variant, label, sizeof label);
    format(msg, sizeof msg, "Diste %s (%d balas). Cambia con Q / E, el boton del medio o /cambiararma.", label, ammo);
    SendWZMessage(playerid, COLOR_GREEN, msg);
    return 1;
}

// ---------------------------------------------------------------------------
// Player lifecycle
// ---------------------------------------------------------------------------

hook OnPlayerConnect(playerid)
{
    CwHandModel[playerid] = 0;
    CwHandVariant[playerid] = -1;
    CwLastWeapon[playerid] = -1;
    CwLastState[playerid] = PLAYER_STATE_NONE;
    CwReattachAt[playerid] = 0;
    CwStatsVariant[playerid] = -1;
    // The asi keeps its icons across reconnects: always send the table once.
    CwIconKnown[playerid] = false;
    CwLastSwitch[playerid] = 0;
    CustomWeapons_ClearCarry(playerid);
    for (new s = 0; s < 13; s++)
        CwSlotLoaded[playerid][s] = CW_LOADED_UNKNOWN;
    return 1;
}

hook OnPlayerDeath(playerid, killerid, WEAPON:reason)
{
    #pragma unused killerid, reason
    // Weapons are lost on death; the class loadout gives new ones on spawn.
    CustomWeapons_ClearCarry(playerid);
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    if (CwHiddenCount > 0)
        CustomWeapons_SendHiddenModels(playerid);
    // Clan may have changed since the last life: force a refresh on the next update.
    CwLastWeapon[playerid] = -1;
    // A new life: nothing stored from the previous one, even if its death was
    // missed (a /cwdar that raced the death stored the weapon invisibly).
    CustomWeapons_ClearCarry(playerid);
    // Clan defaults may differ from the last life: icons before the loadout shows up.
    CustomWeapons_SyncIcons(playerid);
    CwGraceUntil[playerid] = GetTickCount() + CW_GIVE_GRACE_MS;
    // The loadout was given before any stats: every magazine is of unknown size.
    for (new s = 0; s < 13; s++)
        CwSlotLoaded[playerid][s] = CW_LOADED_UNKNOWN;
    return 1;
}

hook OnPlayerUpdate(playerid)
{
    if (CustomWeaponCount == 0)
        return 1;

    new weaponid = GetPlayerWeapon(playerid);
    new PLAYER_STATE:pstate = GetPlayerState(playerid);
    if (weaponid != CwLastWeapon[playerid] || pstate != CwLastState[playerid])
    {
        CustomWeapons_Refresh(playerid);
    }
    else if (CwReattachAt[playerid] != 0 && GetTickCount() >= CwReattachAt[playerid])
    {
        if (CwHandModel[playerid] != 0)
            CustomWeapons_AttachHand(playerid, weaponid, false);
        else
            CwReattachAt[playerid] = 0;
    }
    new now = GetTickCount();
    if (now >= CwReconcileAt[playerid])
    {
        CwReconcileAt[playerid] = now + CW_RECONCILE_MS;
        CustomWeapons_Reconcile(playerid);
    }
    return 1;
}

hook OnPlayerStateChange(playerid, PLAYER_STATE:newstate, PLAYER_STATE:oldstate)
{
    #pragma unused oldstate
    if (CwHiddenCount > 0 && newstate != PLAYER_STATE_ONFOOT)
        CustomWeapons_ClearHand(playerid);
    return 1;
}

// ---------------------------------------------------------------------------
// Damage per variant
// ---------------------------------------------------------------------------

hook OnPlayerDamage(&playerid, &Float:amount, &issuerid, &WEAPON:weapon, &bodypart)
{
    #pragma unused bodypart
    if (CustomWeaponCount == 0 || issuerid == INVALID_PLAYER_ID || !IsPlayerConnected(issuerid))
        return 1;

    new v = CustomWeapons_VariantFor(issuerid, _:weapon);
    if (v >= 0 && CustomWeapons[v][CW_DamageMult] > 0.0)
        amount *= CustomWeapons[v][CW_DamageMult];
    #pragma unused playerid
    return 1;
}

// ---------------------------------------------------------------------------
// Admin: tune the hand position of the variant you are holding
// ---------------------------------------------------------------------------

CMD:cwedit(playerid, params[])
{
    #pragma unused params
    if (Player[playerid][AdminLevel] < 3)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes permisos para usar este comando.");

    if (CwHandVariant[playerid] < 0 || !IsPlayerAttachedObjectSlotUsed(playerid, CW_HAND_SLOT))
        return SendWZMessage(playerid, COLOR_CRIMSON,
            "Saca un arma custom de tu clan (a pie) para ajustar su posicion.");

    EditAttachedObject(playerid, CW_HAND_SLOT);
    SendWZMessage(playerid, COLOR_GREEN,
        "Ajusta el arma y pulsa guardar. Se aplica a todos los que usen esta variante.");
    return 1;
}

hook OnPlayerEditAttachedObject(playerid, EDIT_RESPONSE:response, index, modelid, boneid, Float:fOffsetX, Float:fOffsetY, Float:fOffsetZ, Float:fRotX, Float:fRotY, Float:fRotZ, Float:fScaleX, Float:fScaleY, Float:fScaleZ)
{
    #pragma unused modelid, boneid, fScaleY, fScaleZ
    if (index != CW_HAND_SLOT)
        return 1;

    new v = CwHandVariant[playerid];
    if (response != EDIT_RESPONSE_FINAL || v < 0 || Player[playerid][AdminLevel] < 3)
    {
        // Cancelled (or not allowed): put the saved position back.
        CwLastWeapon[playerid] = -1;
        return 1;
    }

    CustomWeapons[v][CW_OffX] = fOffsetX;
    CustomWeapons[v][CW_OffY] = fOffsetY;
    CustomWeapons[v][CW_OffZ] = fOffsetZ;
    CustomWeapons[v][CW_RotX] = fRotX;
    CustomWeapons[v][CW_RotY] = fRotY;
    CustomWeapons[v][CW_RotZ] = fRotZ;
    CustomWeapons[v][CW_Scale] = fScaleX;

    new query[256];
    mysql_format(Connection, query, sizeof query,
        "UPDATE `clan_weapons` SET `off_x`=%f, `off_y`=%f, `off_z`=%f, `rot_x`=%f, `rot_y`=%f, `rot_z`=%f, `scale`=%f WHERE `id`=%d",
        fOffsetX, fOffsetY, fOffsetZ, fRotX, fRotY, fRotZ, fScaleX, CustomWeapons[v][CW_RowID]);
    mysql_tquery(Connection, query, "", "");

    // Re-attach for everyone holding this variant.
    foreach (new i : Player)
    {
        if (CwHandVariant[i] == v)
            CwLastWeapon[i] = -1;
    }

    new msg[96];
    format(msg, sizeof msg, "Posicion de %s guardada.", CustomWeapons[v][CW_Nickname]);
    SendWZMessage(playerid, COLOR_GREEN, msg);
    return 1;
}
