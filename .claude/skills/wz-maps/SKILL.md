---
name: wz-maps
description: Make, edit or load maps (mappings) for OG Warzone - county map files in the gamemode, the reference library of old maps and prefabs in server/maps, and building in the owner's MapTogether editor. Use when the owner wants to map, sends map code or a screenshot, asks which maps exist, or wants a map in game.
---

# Maps in OG Warzone

## Where things live

- **In game:** `server/gamemodes/modules/maps/`. `core.pwn` loads only the active
  county's maps; `ls.pwn`, `sf.pwn`, `lv.pwn`, `rc.pwn` (Red Country), `tr.pwn`
  (Tierra Robada) each have `Maps_XX_Load()` (objects) and
  `Maps_XX_RemoveBuildings(playerid)`; `global.pwn` is always loaded (interiors,
  events). Inside these files `CreateDynamicObject` is redirected to
  `Maps_CreateObject` (`maps.pwn`), which tracks the id, so never write
  `DestroyDynamicObject` for map objects. Loading is triggered from
  `boundaries.pwn` (`Maps_OnCountyChange`): start-up, the 6 h rotation and
  `/cambiarcondado`, always before players are teleported.
- **Reference library (not loaded):** `server/maps/library/**.json`, catalog in
  `server/maps/README.md`. Every old map (Texture Studio + the old
  `filterscripts/maps.pwn`, which no longer runs) with textures resolved. Read
  the README catalog first: it says what each map is, where, and which file is
  the newest version of each place.
- **Source of the library:** Texture Studio at
  `C:\Users\omarv\OneDrive\Documentos\SAMP\Texture Studio 2.0 TM (todos zc)`
  (`scriptfiles/tstudio/SavedMaps/*.db`). Regenerate with
  `server/scripts/maps/tstudio_import.py` (command in the README).

## Rules

- **County:** decide with the polygons in `server/scripts/maps/wz_counties.py`
  (copy of `boundaries.pwn`). The polygons overlap (SF airport: SF+RC, the
  Missouri: SF+TR, CML: LV+RC); a map in an overlap must load in both counties
  (put it in a stock and call it from both `Maps_XX_Load`).
- **Outside every county = not used** (owner's decision): don't bring back the
  `archived/` maps as they are; they can be moved to a real place with
  `library_to_pawn.py --at`.
- **RemoveBuildingForPlayer** can't be undone without reconnecting, so all
  counties' removals run on connect. Only remove what the map really replaces,
  and check it doesn't break another county's map or a zone.
- **Object budget:** a 0.3.DL client can have 2000 objects at once (owner, nov
  2026), shared by every map, base and system object around the player. The owner
  doesn't want one map to take it all: aim for **~400 objects per map, 600 at
  most**, and add up what streams at the same spot (neighbouring maps, zones,
  props). `nueva-faa` (844) is the example of too much. Prefer big GTA pieces over
  many small ones, and give small props a short draw/stream distance. The
  gamemode doesn't call `Streamer_SetVisibleItems`, so the Streamer's own default
  applies; check it before relying on the full 2000.
- **Text:** `.pwn` text seen by players is ASCII (no accents) unless the file is
  already cp1252; library texts can carry cp1252 accents. See CLAUDE.md encoding.
- Map objects are world-wide (worldid/interiorid -1) unless it's an interior.

## Bringing a library map into the game

1. Pick the file from the README catalog (the "vigente" one for that place).
2. `python -I server/scripts/maps/library_to_pawn.py server/maps/library/<x>.json`
   prints the object block and the RemoveBuilding block. Put the objects in a
   stock of their own inside the county file (e.g. `static stock Maps_TR_NuevaFaa()`
   called from `Maps_TR_Load`) so maps stay separate and easy to remove.
3. Compile from the repo root:
   `./server/qawno/pawncc.exe gm.pwn -Dserver/gamemodes '-;+' '-(+' -d3`.
   On start-up the log shows `[maps] loaded county N (M objects)`.

## Starting a mapping session

1. Ask (or infer) **where** it goes and **what** it is: the county decides the
   file, and an overlap means two counties. Check there is nothing of ours there:
   the in-game county files and the library (`index.json` has every `center`).
2. **References:** the owner's favourites are in "Referencias favoritas" in the
   README (`sf/barco` = USS Missouri, `tr/colmena` = Vorkuta). They are reference
   only: copy ideas, pieces and textures, never load them as they are. Pieces:
   `prefabs/` (towers, checkpoints, barriers, sheds, flags).
3. **In MapTogether** (tools `mcp__33250cf2-...__*`): `view` first (if it says the
   editor isn't connected, ask the owner to open it and turn on "Use your own
   Claude"). `list_objects` before changing what the owner already built. Put
   references or pieces next to the work site in their own group:
   `python -I server/scripts/maps/maptogether.py to-place <map> --at X Y Z --rz A --out <scratch>.json`
   gives the `objects` array for `place` (max 2000 per call). Build in big batches,
   one group per part, `screenshot` after each step. Delete reference groups
   before exporting.
4. **Back to the game:** take the finished objects with `list_objects`, save the
   result as JSON in the scratchpad, then
   `maptogether.py from-list <file> --name <name> --out server/maps/library/<county>/<slug>.json`
   (the new map becomes reference material too) and
   `library_to_pawn.py <that file>` for the code. Removed buildings don't come
   back with `list_objects`: take them from the editor's own export, or write them
   by hand. Put the code in a stock of its own in the county file.
5. Compile and tell the owner to test it on the local server. Don't start the
   server or the game yourself (see memory).

**Tested in the editor (nov 2026):**
- `place` takes materials as `[{"index", "type": "texture", "model", "txd", "texture", "color"}]`
  (ARGB unsigned), and `list_objects` returns them as `{"<index>": {...}}`.
- Text materials (`{"type": "text", ...}`, see `set_material`) haven't been tried.
- **SA-MP's added objects are refused:** a `place` batch with any id from 18631 to 19999
  (concrete blocks 18766, walls 19362/19376/19456, fences 19868...) fails entirely
  with "Model ... is not in the mapper's game files", and `search_models type:"samp"`
  finds nothing. That's 53 % of the old maps' objects (`to-place` leaves them out and
  says how many).
- Most likely the editor reads a GTA folder without SA-MP's `samp.img`; that is the
  owner's editor setting. Until it changes, build with GTA models in the editor and
  add SA-MP pieces in the code, checking them in game.
- Clean up after tests with `undo` (only undoes Claude's own steps).

## Custom objects (first one: ChAES, nov 2026)

> The ChAES itself was taken out of the game (nov 2026, owner's call): nothing is registered in `maps/models.pwn` now. The lessons below still apply to the next custom map.

Pieces GTA doesn't have, taken from a map mod (`dff` + `txd` + `col` + its `.ipl`):

1. **Look before choosing.** Mods often carry hundreds of MB and pieces that only
   make sense next to their neighbours (ChAES: the turbine-hall gallery
   `chaes_16` only closes the back once `chaes_17` is beside it). **Take whole
   blocks, not hand-picked pieces:** the first ChAES try (core only, cut halls,
   patch walls) kept showing holes on every side; the final one is units 3-4
   whole. Measure the footprint of what you take and find flat ground that size
   first (`ground` on a grid; the mod assumes flat ground). San Andreas has
   almost none big enough: build it. SA-MP's hill 11695 (`Hill250x250Rocky2`,
   250 x 250, flat grass top at z + 32.54, rocky cliffs) makes an island or
   plinth; overlap them ~90 m so the irregular outlines merge (ChAES: 6 hills
   at z -20.5 in the river north of Blueberry, top at 12). GTA's big "flat"
   pieces (airport grounds, docks, the mod's own slabs) have holes and steps.
   Keep the mod in
   its own scratch folder (it may bring `.exe`/`.asi`: never run them). Ripped
   models have hash texture names; tell the owner where the assets seem to come
   from. Every model is downloaded by every player: aim for a few MB.
2. **Build:** `python -I server/scripts/maps/custom_objects.py build <mod dir> --models ...
   --prefix wzm_<map> --txd wzm_<map> --out server/models [--replace-tex OLD=NEW]
   [--clip NAME:y<-5,x>3]`. It rebuilds geometry from the Bin Mesh (drops unused
   vertices: ChAES went 258 MB -> 15 MB), embeds each `.col` in its `.dff`
   (0.3.DL takes custom-object collision from the dff; MapTogether shows
   `collides: true`), merges the used textures into one TXD with mipmaps and
   trilinear filtering, and can cut a big piece (`--clip`, geometry and
   collision, model space; the cut stays open, close it with another piece).
   Textures missing from every TXD (they come from the mod's base game) are
   reported: point them to another with `--replace-tex`.
3. **Layout:** `custom_objects.py ipl <mod>.ipl --models ... --origin X Y Z --at X Y Z --rz A`
   prints the mod's own layout moved to our spot (IPL quaternions are stored
   conjugated: SA-MP rz = -2·atan2(qz, qw)). Pick a flat place: mod pieces
   assume flat ground and float on slopes.
4. **MapTogether:** the owner imports the `.dff` + `.txd` in "My objects"
   (`search_models` then finds them with ids -1000, -1001...). Place, check every
   side with screenshots (open backs, floating slabs), then `list_objects` for the
   final positions. Find removals with `find_buildings`; LOD ids come from the
   text IPLs in the GTA folder (`D:/Rockstar Games/Warzone GTA/data/maps`).
5. **Game:** ids from -4001 down in `maps/models.pwn` (`Maps_AddModel`,
   registered at boot by `core.pwn`), objects in a stock of the county file with
   a long stream/draw distance (800 for big buildings).

ColAndreas (server raycasts) doesn't know custom collision. Still to check in
game with the first map: that 0.3.DL downloads and collides like the editor.
