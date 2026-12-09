---
name: wz-custom-vehicles
description: Add a new custom vehicle (its own GTA model id, without replacing a base car) to OG Warzone from a mod's .dff/.txd and readme (handling.cfg line, carcols). Use when the owner sends a car mod or asks to add, test or ship a custom vehicle.
---

# Add a custom vehicle to OG Warzone

How it works (details in `CLAUDE.md`, "Vehículos custom con ID propio"): the server
creates the car with its **parent model** (400-611), and each player's `warzone.asi`
registers `<name>.dff/.txd` as a new model id (15065 + row id - 1) and swaps the model only for players whose asi confirmed (RPC 226 + ORPC 164).
Everyone else sees the parent. Handling and colours come from the DB row.

The files reach players **like skins**: the server also registers them as artwork
(`AddSimpleModel`, id `-3000 - row id`, never used by any object) only so 0.3.DL
downloads them on connect. 0.3.DL caches them as
`Documents\GTA San Andreas User Files\SAMP\cache\<ip>.<port>\0x<CRC32>.dff/.txd`; the asi
finds them there with the CRCs the server sends (columns `dff_crc` / `txd_crc`) and
checks the CRC of the bytes. Fallback: `<GTA folder>/models/wz_vehicles/<name>.dff/.txd`.

0.3.DL only keeps a `.dff` that validates as a simple object; a car gets
`Could not validate 0x....dff. Error(44017) Deleting..` in the chat. So the served `.dff`
is **wrapped**: vanilla `faketarget.dff` (522 bytes, one atomic, no texture) with the
car's whole `.dff` inside its clump Extension, in chunk `0x00575A01` (unregistered
plugin id, RenderWare skips it). The asi (`unwrap_carrier` in `vehicles.rs`) takes the
car out. The `.txd` is served as is. Never copy a raw car `.dff` into `server/models/`.

Reply to the owner in rioplatense Spanish. Don't open the server, Docker, the launcher
or the game without asking (see memory); don't touch R2 / production without warning.

## 1. Prepare the files

1. Put the mod in its own empty folder (untrusted download). Find the car's `.dff` and
   `.txd` (the ones that replace a vanilla car, e.g. `turismo.dff`), and the readme with
   the `handling.cfg` line and the `carcols.dat` line.
2. Pick a `name`: lowercase letters, digits and `_`, **max 19 chars** (e.g. `turismo_r`).
   Copy as `server/vehicles/<name>.dff` / `.txd` (the original files, gitignored).
3. Validate and pack into `server/models/` (what the server serves; the deploy uploads it):
   ```
   python -I server/scripts/vehicles/vehicle_files.py --pack server/vehicles server/models
   ```
   (`--check server/vehicles` only validates.)
   - 0.3.DL kills the game if a frame name is longer than 24 chars ("FrameNode name was
     too long"). Rename the frames in the `.dff` if so (common with cars from other games).
   - For each valid pair `--pack` writes the wrapped `.dff` + the `.txd` and prints the
     `UPDATE custom_vehicles SET dff_crc = ..., txd_crc = ...` for step 3 (CRCs of the
     **served** files). **Repack and update the row whenever a file changes**: a stale CRC
     means players don't find the file and see the parent model.
   - To test the pipeline with no real mod: `--extract <gta3.img> sultan wz_sultan <dir>`.

## 2. Pick the parent model

The parent defines what the server and the anticheat think the car is: seats, sync, damage,
size of the collision. Use the vanilla car the mod replaced (Turismo R → 451 Turismo).
Not inherited by the custom: sirens, trailers, vehicle weapons, anything tied to the
original id. **Exception (nov 2026, untested in game):** parents that are helicopters,
planes or the Rhino (432) get their parent identity in the simulation through
`vehicle_alias.rs` (see CLAUDE.md), so the tank turret, Hunter rockets, Hydra VTOL,
Rustler guns and heli controls work. Boats and cars are not aliased. Log lines
`vehicle_alias:` in warzone-client.log; a `no_vehicle_alias` file disables it.

## 3. Add the DB row

Table `custom_vehicles` (created by `connection.pwn`):

| column | value |
|---|---|
| `name` | file name without extension |
| `nickname` | display name (ASCII, it reaches the SA-MP chat) |
| `parent_model` | vanilla id from step 2 |
| `handling` | the readme's `handling.cfg` line **as is**, including the first token (name). NULL = parent's handling |
| `colors` | carcols pairs without the name: `"6,0 1,0 3,0"` (max 8 pairs). NULL = random parent colours |
| `dff_crc`, `txd_crc` | `"0x5E48CFF0"`, from `vehicle_files.py --pack` |

Sanity-check the handling before inserting: readmes have typos (the Turismo R one had
suspension damping 300 instead of ~0.3). Compare each value with the parent's line in
`data/handling.cfg`; ask the owner if something is off by orders of magnitude.

Local: `docker exec mysql_samp mysql -uroot -padmin wz_db -e "INSERT INTO custom_vehicles (name, nickname, parent_model, handling, colors) VALUES (...)"`.
The row `id` gives the model id: `15065 + id - 1`. Max 64 rows / up to model 15999.
New rows need a **server restart** (the list is loaded at startup).

## 4. Files on the client

Nothing to do: with the packed files in `server/models/` and the CRCs in the row, 0.3.DL
downloads them when the player connects (once; then they stay in its cache). Tested
locally with the Turismo R (nov 2026). Server log at boot:
no `could not register the files` / `dff_crc / txd_crc empty` lines for the car.
`models/wz_vehicles/` in the GTA folder (plain or wrapped files) still works as a local
override; to be sure a test uses the download, rename that folder first.
No R2 / launcher release needed.

## 5. Test

1. Restart the local server, launch with the dev launcher (`cd launcher && npm run start:dev`,
   it points at 127.0.0.1) only if the owner asked.
2. In game, admin 3: `/cvcrear <id>`. The message says whether your client registered it.
3. Check `warzone-client.log` (asi log: next to the splash, or `%LOCALAPPDATA%\com.warzone.launcher\warzone\`): `vehicles:` lines
   for the registration (a `not in the 0.3.DL cache` line means wrong CRC or the download
   failed; look for `Could not validate` in `SAMP\chatlog.txt`), `handling: self-check ok` and `applied` for the handling.
   A failed self-check (player's `data/handling.cfg` differs from memory) means no custom
   handling is applied, by design.
4. Freeze when the car first streams in is worked around by `input_fix.rs` (replays a chat
   open+close on the same frame). If the player freezes again, look there first.

## 6. Production

Gamemode: `bash server/scripts/deploy/deploy-ec2.sh` (owner's OK first). Insert the same
row in the EC2 database (Adminer tunnel or `sudo mysql wz_db`); the id may differ from
local (the client matches files by `name`, the model id comes from the server). Restart and
check the log.
