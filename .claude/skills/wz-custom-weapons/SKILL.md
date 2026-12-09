---
name: wz-custom-weapons
description: Add or tune a custom clan weapon in OG Warzone (own 3D model on top of a GTA weapon, damage, fire rate, clip, accuracy, spread/bloom) and hand out extra weapons in the virtual slot (two rifles at once, Q/E). Use when the owner sends a weapon mod, asks for a clan's weapon, or wants to change a weapon's stats.
---

# Custom clan weapons in OG Warzone

Reply to the owner in rioplatense Spanish. Don't open the server, Docker, the launcher or
the game without asking (see memory); warn before touching production / R2.

## How it works (read once)

A custom weapon is a **variant of a GTA weapon** (e.g. M4 = 31): sync, open.mp,
`weapon-config` and the anticheat only ever see the base weapon. Code:
`server/gamemodes/modules/systems/combat/custom_weapons.pwn` (header explains it) and in
`launcher/warzone-client/src/`: `weapons.rs`, `weapon_stats.rs`, `weapon_switch.rs`.

- **Look:** the model is a SA-MP custom object (`AddSimpleModel`, downloaded by 0.3.DL like
  the skins) attached to the right hand (attached-object slot 9). `warzone.asi` stops
  drawing GTA's own model of every base weapon that has a variant (WZ-UI command 2), so
  players holding that base without a variant get the vanilla model attached instead.
- **Damage:** `damage_mult`, applied by the server.
- **Handling** (decided by the shooter's game): the server sends the variant's values to
  whoever holds it (WZ-UI command 3) and the asi rewrites GTA's weapon table in that
  player's game (`0xC8AAB8`, checks the entry's model first). Dynamic spread each frame =
  accuracy / (1 + bloom). `weapon-config`'s fire-rate check is relaxed to the fastest
  variant of each base.
- **HUD icon:** GTA draws `<model>icon` from the vanilla weapon's TXD. `prepare_weapon.py`
  keeps the mod's own icon (any `*icon` texture) in the variant's TXD as `wzicon`; the
  server sends each player the whole table "base weapon -> CRC32 of its variant's TXD"
  (`txd_crc`, WZ-UI command 10) on spawn and whenever a variant changes, always before the
  give, and `weapon_icons.rs` preloads every TXD of it from the 0.3.DL cache (`SAMP\cache\<server>\0x<CRC>.txd`)
  and hands the HUD `wzicon` instead of GTA's (only at the lookup in `CHud::DrawWeaponIcon`,
  `0x58D84B`, whenever that base weapon is in hand). No `txd_crc` or no icon = GTA's.
  Sending only "the weapon in hand" made the vanilla icon flash for a frame on every
  switch: the table is what avoids it.
- **Who gets which:** a clan's **default** variant for a base weapon is its row with the
  **lowest id**: every member holding that base weapon sees and uses it automatically.
  Other variants (and weapons of other clans) are handed out with
  `CustomWeapons_GiveExtra` / `/cwdar`.
- **Virtual slot:** up to 3 weapons per GTA slot (`CW_MAX_PER_SLOT`): GTA holds one,
  the server keeps the rest with their ammo. Q/E walk through them in a fixed order (E:
  first → last → next slot; Q: last → first → previous slot); the middle mouse button
  and `/cambiararma` rotate too. See "Virtual slot internals" below before touching it.

## Add a new weapon

### 1. Prepare the model

The mod usually replaces a GTA weapon (`m4.dff` / `m4.txd`, `ak47.dff`...). Put it in
its own empty folder (untrusted download), then:

```
python -I server/scripts/skins/prepare_weapon.py <src.dff> <src.txd> wpn_<name> --out server/models
```

It prints `txd_crc = 0x...`: put it in the row (step 2), otherwise the HUD keeps GTA's
icon. Many mods carry GTA's own icon unchanged (the SS M4 and rocket launcher did): pass
GTA's TXD of that weapon with `--vanilla-txd` and an identical icon is dropped (then leave
`txd_crc` empty). Get it with
`python -I server/scripts/vehicles/vehicle_files.py --extract "<GTA>/models/gta3.img" m4 m4 <dir>`
(`heatseek` for the rocket launcher icon, `minigun`, `silenced`, `chromegun`...). If it says
"no own HUD icon", there is nothing to swap. Mods often name the icon after another weapon
(`desert_eagleicon` in a silenced pistol): the first `*icon` is used.
Re-running the script on an existing weapon changes the TXD, so update `txd_crc` too.

It converts it to what 0.3.DL accepts: RenderWare 3.6, one atomic, frame names ≤ 24
chars, texture names ≤ 31 chars (else Error 44007), TXD as DXT with mipmaps, power of two,
≤ 512 px (`--max-tex`). If it reports a gun-flash atomic, remove it before shipping.
Name: `wpn_<something>`, short. Mods made for RW 3.3 showed "Failed to load model"
until converted, so always run the script, even if the files look fine.

### 2. Add the row in `clan_weapons`

One row per variant (created by `connection.pwn`):

| column | value |
|---|---|
| `clan_id` | the clan's id (`clans` table) |
| `name` | `wpn_<name>` (files in `server/models/`) |
| `nickname` | name shown in game (ASCII) |
| `base_weapon` | GTA weapon id: 22-38 (e.g. 24 Deagle, 25 shotgun, 29 MP5, 30 AK-47, 31 M4, 33/34 rifles) |
| `model_id` | custom object id, **unique**, between -1000 and -30000. Convention: `-2000 - id` (vehicles use -3000 - id) |
| `off_*`, `rot_*`, `scale` | position in the hand. Leave 0 / 0 / 1 and tune with `/cwedit` (step 4) |
| `txd_crc` | CRC32 of `wpn_<name>.txd` as printed by the script (`0x00C3D6E1`); empty = GTA's HUD icon |
| `damage_mult` | 1 = GTA damage, 1.2 = +20% |
| `clip_size` | rounds per magazine, 0 = GTA's |
| `fire_rate` | 1 = GTA's, 1.3 = 30% faster |
| `accuracy` | 1 = GTA's, 0.8 = 20% less accurate |
| `bloom_shot`, `bloom_move`, `bloom_max`, `bloom_recover` | spread added per shot / while moving, its cap, and how fast it recovers. `bloom_max` 0 = no dynamic spread |

Examples in the local DB (clan 6): "M4 Realista" (clip 30, bloom 0.12 / 0.5 / 1.5 / 1.8)
and "M4 CQB" (clip 20, fire_rate 1.3, accuracy 0.8, more bloom). Two variants may share
the same files (each with its own `model_id`).

Rows are loaded at boot: **restart the server** after adding or changing one. Boot log:
`[custom_weapons] registered N models, hiding M vanilla held models`.

### 3. Hand out extras (optional)

Admin 3, with the player online: `/cwdar [player] [weapon id] [ammo] [variant]`.
`variant` = the `clan_weapons` id, `0` = vanilla GTA weapon, empty = that player's clan
default. If the slot is busy the weapon goes to the virtual slot (max 3 per slot).
From code: `CustomWeapons_GiveExtra(playerid, weaponid, variant_index, ammo)`
(`variant_index` is the loaded index, `CustomWeapons_IndexByRow(rowid)`, or -1).

### 4. Tune the position in the hand

In game, admin 3, holding the weapon: `/cwedit` opens the attached-object editor; saving
writes the offsets/rotation/scale to the row and applies them to everyone holding it.

### 5. Production

Deploy (`bash server/scripts/deploy/deploy-ec2.sh`, owner's OK first) uploads
`server/models/`. Insert the same rows in the EC2 database (Adminer tunnel or
`sudo mysql wz_db`; `clan_id` must be the production clan's id, check it there; same
`txd_crc` as local, the files are the same) and restart. If the asi changed, players also need the new `warzone.asi` from R2
(`npm run copy:warzone-client` in `launcher/`, then upload `.asi` + `updates.json`).

## Limits today

- Every variant **needs its own model**: rows without `model_id` are not loaded. A
  "stats only" variant (vanilla look, other numbers) is not implemented yet (small change:
  load rows without a model and don't hide the vanilla model for them).
- Only weapons 22-38 (guns). Stats apply only to the variant in hand.

## Virtual slot internals (for changes)

- The **server owns the order**: `CwCarry` holds the stored weapons, `CwHandPos[slot]` is
  the position of the weapon GTA holds (0 = first). It is sent with the extras count in
  WZ-UI command 4 (13 + 13 bytes); the asi never keeps its own count.
- Rotating = `CustomWeapons_RotateSlot`: `GivePlayerWeapon` of the same slot replaces the
  weapon, then `SetPlayerAmmo` (GTA adds the old weapon's ammo otherwise). **Never use
  `RemovePlayerWeapon`** there: open.mp resets and re-gives every weapon, which flashed the
  HUD and made the slot flicker.
- RPC 225 actions: 1 / 2 rotate in hand (E / Q); 3 / 4 **enter** a slot from the left /
  right: the asi predicts the slot GTA goes to (`predict_slot`) and, if the weapon there is
  not the end it enters by (first for E, last for Q), skips GTA's switch and the server
  rotates and arms it (`CustomWeapons_EnterSlot`). Preparing on *exit* was tried and
  broke reversing direction.
- The asi's camera check reads `0xB6F858` (player weapon camera mode: 0 not aiming, 53
  aiming a rifle); GTA itself refuses to switch in 7, 8, 34, 39, 42, 51.
- Log: `warzone-client.log` (`%LOCALAPPDATA%\com.warzone.launcher\warzone\`) prints every
  Q/E with slot, extras, position, camera and the decision.
