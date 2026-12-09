# Seasons and ODI (WZ)

Handoff document for the seasons system and the ODI terminal, adapted to the real WZ stack.

Act 0's player-facing posts live in [ACTO_0_GUION_EXTENSO.md](ACTO_0_GUION_EXTENSO.md). The plot does not branch on who wins. The winning clan is told where the next fight is before anyone else.

## Scope

**In scope:** seasons, chapters and branches (variants), influence, ranking, manual chapter resolution by staff, ODI (including the initial lore), cinematics, hourly events (signal, truck and hvt) and a manual score window for mini and canonical events, personal money payouts and the perks system (see [Perks](#perks)).

Every system plugs into the same entry points:

- `Season_Grant(playerid, activity[], influence, detail[])` and `Season_GrantClan(clanid, activity[], influence, detail[])` for every reward.
- `Season_ResolveChapter(winnerClanId, outcome[])` to close a chapter (called by `/tresolver`).
- `odi_access` rows to unlock documents (written by `/todiacceso` and by events).

No enrollment: every clan takes part while a season is active. Players without a clan earn personal influence but add nothing to any clan.

## Stack facts (phase 0)

- open.mp, `MAX_PLAYERS 150`. Compile from the repo root:
  `server/qawno/pawncc server/gamemodes/gm.pwn -Dserver/gamemodes "-;+" "-(+" -d3`
- No YSI. pp-hooks (`handler_inverted_return`), Pawn.CMD + sscanf2, pp-mysql, pp-dialogs (`AwaitDialog`), foreach, streamer, PawnPlus.
- MySQL 5.7 (`wz_db`), no CTE or window functions. Schema is created with `CREATE TABLE IF NOT EXISTS` at boot (`connection.pwn` calls `Season_CreateTables`).
- Account: `Player[playerid][ID]`, `Player[playerid][Logged]`. Clan: `PlayerClan[playerid][ClanID|ClanTag|ClanColor]`. Admin: `Player[playerid][AdminLevel]`.
- AFK: `IsPlayerPlaytimeAfk()` (180 s idle or 10 s tabbed out).
- CEF: single browser `BROWSER_UI = 1`, SPA in `server/cef/webviews/ui`, build target `chrome100`.

## Season state

`Season_IsActive()` is an in-memory flag loaded once at boot. It only changes through staff commands:

- `/tiniciar <id>` moves a `draft` season to `active` and opens its first chapter.
- `/tcerrar` moves the active season to `finished` (confirmation dialog).
- Resolving the last chapter with `/tresolver` also finishes the season.

`starts_at` / `ends_at` are informative only. Without an active season no season timer runs and WZ behaves exactly as before.

## Modules

`server/gamemodes/modules/season/`:

| File | Responsibility |
|---|---|
| `season.pwn` | Index, include order |
| `season_config.pwn` | Tunable values |
| `season_bridge.pwn` | Only file that reads gamemode state (player, clan, admin, AFK, CEF panels) |
| `season_db.pwn` | `CREATE TABLE` statements |
| `season_core.pwn` | Shared state, player load, public callbacks |
| `season_state.pwn` | Season and chapter lifecycle, `Season_ResolveChapter` |
| `season_economy.pwn` | `Season_Grant`, `Season_GrantClan`, presence timer, passive diminishing returns, multiplier |
| `season_odi.pwn` | ODI terminal (CEF), access filtering, views log, image grants |
| `season_event.pwn` | Event engine: scheduler, start/tick/win/end, rewards, ODI banner |
| `season_event_signal.pwn` | Antenna signal type |
| `season_event_truck.pwn` | Armored truck type |
| `season_event_hvt.pwn` | High value target type |
| `season_cinematic.pwn` | Cinematic player (camera in Pawn, bars and subtitles in CEF) |
| `season_cmds.pwn` | Player and staff commands |

`season.pwn` is included in `gm.pwn` right after `modules/systems/systems.pwn`, so every panel and helper it touches is already defined. `Season_CreateTables()` runs at the end of `CreateTablesIfNotExists()`.

CEF views: `server/cef/webviews/season/` (`odi`, `cinematic`). Web-app: `web-app/src/app/api/odi/img/[token]/route.ts`.

Preview the terminal without the game: `npm run dev` in `server/cef/webviews/ui` and open `/?demo=odi` (dev only, the demo data is not bundled).

## Tables

| Table | Purpose |
|---|---|
| `seasons` | name, informative dates, status (draft, active, finished) |
| `season_chapters` | season, order, title, status (pending, active, resolved), active branch, winner, outcome |
| `season_branches` | chapter, code, required previous outcome (NULL = default), boundary |
| `season_player_stats` | per season and account: clan, personal influence, passive minutes today, presence minutes, last seen, lore notice flag |
| `season_clan_stats` | per chapter and clan: influence, presence minutes, objective score, final score |
| `season_activity_log` | every `Season_Grant` / `Season_GrantClan` call (user_id 0 for clan-only grants) |
| `season_cinematics`, `season_cinematic_steps` | cinematic code, title, and camera steps |
| `season_event_spots` | event locations: type (signal, truck, hvt), boundary, name, position, truck drop point, enabled |
| `season_events` | event history: season, chapter, type, kind (hourly, mini, canon), spot, status, winner, reward doc/fragment, outcome hint |
| `odi_documents` | season, chapter, code, category (lore, intel, transmission), pool flag, title, classification, body, reliability, is_fake, public_at, order |
| `odi_fragments` | document, order, title, body, image |
| `odi_access` | clan, document, fragment order (0 = full document), source |
| `odi_views` | account, clan, document, IP, date |
| `odi_image_grants` | one-use image token, account, image, expiry |

Presence is written once per minute with a single multi-row `INSERT ... ON DUPLICATE KEY UPDATE` per table, not one query per player. Presence is recorded in the stats tables; `season_activity_log` stores the discrete grants.

## Rules

- Influence is the only season currency. Each player has personal influence for the season; the clan influence of a chapter is the sum of what its members earn plus clan-only event rewards.
- Passive influence: 1 point per active (non-AFK) minute up to `SEASON_PASSIVE_SOFT_CAP` minutes per day, then 1 point every `SEASON_PASSIVE_SLOW_EVERY` minutes. Multiplied by `/tmult`.
- Ranking: per chapter influence, plus influence per active member (members seen in the last 7 days).
- Chapter resolution: the next chapter activates the branch whose `required_outcome` matches the outcome; otherwise the branch with `required_outcome IS NULL`. Without a next chapter the season finishes. Cinematic `cap<order>_<OUTCOME>` plays after the resolution and `cap<next>_intro` after it.

## ODI

- In-game view of the CEF SPA. Pawn queries MySQL, filters by clan access and only emits what the player may see.
- Lore documents (`category = 'lore'`) are readable by everyone once their season is no longer `draft`. They are pinned in "Expediente inicial".
- Intel documents: full access if `public_at` passed or the clan has fragment 0; partial if the clan has some fragments; otherwise listed as locked (code only) while their season is active.
- Sealed fragments send neither title nor body. `is_fake` never leaves the server; only reliability is shown.
- Every read is logged in `odi_views` (account, clan, document, IP). Visible watermark with name, clan and account ID.
- Images: Pawn inserts a one-use token in `odi_image_grants` (60 s) and the view loads `ODI_IMAGE_BASE_URL/api/odi/img/<token>`. The web-app validates and consumes the token and serves the file from `ODI_IMAGE_DIR`.
- `/todiacceso <clanid> <docid> [fragment]` grants access; members with the terminal open get the unlock live.
- Body and fragment texts are sent in chunks; keep each text under 4000 characters.

## Events

One engine, one event at a time, only while a season is active and with no minimum player count.

- **Hourly:** signal, truck and hvt only. The scheduler warns at minute `EV_ANNOUNCE_MINUTE` and starts a random type at the top of the hour. The spot is picked from `season_event_spots` of the active boundary (boundaries rotate every 6 h). Events last `EV_DURATION_SECS` and expire without a winner. Staff can start one immediately with `/tevento <type> [spot]`. An hourly win does not grant an ODI document.
- **Mini and canonical:** no map type. Staff opens a score window with `/tregistro abrir <mini|canon> <name>`. While it is open, each clan kill (killer has a clan, victim is not that clan) and each zone capture adds one point. `/tregistro sumar <clanid> <points>` adds or removes points for anything else. `/tregistro` shows the board. `/tregistro cerrar` gives the win to the unique leader; a tie or an empty board needs `/tregistro cerrar <clanid> [OUTCOME]`. `/tregistro cancelar` closes it with no winner. A mini win grants the next locked fragment (or the whole document, if it has none) of a `pool = 1` intel document. A canonical window does not grant a document. It locks perk swaps and, on a win, resets the perk cycle and suggests `/tresolver`. A restart cancels a window that was still open.

Types:

- **Signal (antenna):** hold a `EV_SIGNAL_RADIUS` area on foot. Progress accumulates per clan and pauses while two clans are inside. First clan to `EV_SIGNAL_HOLD_SECS` wins.
- **Truck:** an armored truck (`EV_TRUCK_MODEL`) shown to everyone as a radar objective. Only the driver sees the drop race checkpoint. Delivered by a clan member = win; destroyed or lost = failed event.
- **HVT:** an invulnerable surrendered actor. A clan must hold `EV_HVT_RADIUS` around it for `EV_HVT_HOLD_SECS` in a row with no rivals inside; an empty area or a new holder restarts the count.

Rewards:

- Winning clan: `EV_CLAN_INFLUENCE` via `Season_GrantClan`. Members who took part (inside the area, or in or near the truck): `EV_PARTICIPANT_INFLUENCE` each via `Season_Grant`.
- Participants of the winning clan also receive personal money through `Season_GiveMoney`: `EV_MONEY_HOURLY` ($3000) for an hourly fight, `EV_MONEY_MINI` ($3000) for a manual mini, `EV_MONEY_CANON` ($6000) for a manual canonical. `OnSeasonEventReward(playerid, kind)` fires for each of them.
- Only a won mini grants ODI intel: the next locked fragment, or the whole document if it has no fragments, of a `pool = 1` intel document of the season. Hourly fights and canonical windows do not. Grants are not rolled.
- Grants are written to `odi_access` with `source = 'event'` and pushed live with `Odi_NotifyUnlock`.

The ODI shows the current event in its top bar (`odi:event(type, title, status, remainingSecs, detail)`, status announce, running, won, expired or cancelled). Events left `running` by a crash are marked `cancelled` on boot.

## Commands

| Command | Level | Description |
|---|---|---|
| `/temporada` | player | Season summary |
| `/odi` | player | Open the ODI terminal |
| `/tranking [chapter]` | player | Clan influence ranking |
| `/ttemporadas` | 3 | List seasons |
| `/tiniciar <id>` | 3 | Activate a draft season |
| `/tcerrar` | 3 | Finish the active season |
| `/trecargar` | 3 | Reload season data from the database |
| `/tresolver <clanid> <outcome>` | 3 | Resolve the current chapter |
| `/tmult <value>` | 3 | Global multiplier (memory only, resets to 1.0 on restart) |
| `/todiacceso <clanid> <docid> [fragment]` | 3 | Grant ODI access |
| `/tcine <code>` | 2 | Play a cinematic for everyone |
| `/tevento <signal\|truck\|hvt> [spot\|0]` | 3 | Start an hourly event now |
| `/tregistro` | 3 | Show the open mini or canonical score window |
| `/tregistro abrir <mini\|canon> <name>` | 3 | Open a score window |
| `/tregistro sumar <clanid> <points>` | 3 | Add or remove extra points |
| `/tregistro cerrar [clanid] [outcome]` | 3 | Close the window and pick the winner |
| `/tregistro cancelar` | 3 | Close the window with no winner |
| `/teventocancelar` | 3 | Cancel the running event |
| `/teventopos <type> <name>` | 3 | Save the current position as a spot of the active boundary |
| `/teventodest <spot>` | 3 | Save the current position as the drop point of a truck spot |
| `/teventos` | 3 | List spots of the active boundary and the event status |
| `/teventoauto <0\|1>` | 3 | Pause or resume hourly events (memory only) |
| `/perks` | player | Open the perks panel |
| `/tperksreset` | 3 | Close the current perks cycle and start a new one (everyone loses their perks) |
| `/tperkgive <id> <key>` | 3 | Give a perk of the current cycle to a player for free |

## Callbacks

Fired with `CallLocalFunction`; other modules can `hook` them:

- `OnSeasonStateChanged(seasonId, bool:active)`
- `OnSeasonChapterChanged(oldChapterId, newChapterId)`
- `OnSeasonCinematicEnd(const code[])`
- `OnSeasonEventReward(playerid, kind)`: once per rewarded participant of the winning clan (`kind` is `EV_KIND_*`).
- `OnSeasonCanonWon(clanid)`: after a canonical event is won and cleaned up.
- `OnSeasonCanonRunning(running)`: 1 when a canonical event starts, 0 when it ends for any reason.

## Money

Personal money (`GivePlayerMoney`) is the currency for perks; influence is never spent. Every payout goes through `Economy_GiveMoney(playerid, amount)` in `player_stats.pwn`, which also refreshes calling cards and the economy tops.

Activating a season (`/tiniciar`, `SEASON_LOAD_ACTIVATED` only) calls `Season_ResetEconomy`: every account's `users.money` and every connected player's cash go to 0, and that season's `season_player_stats`, `season_clan_stats` and `season_activity_log` rows are deleted. Boot and `/trecargar` do not reset anything.

| Source | Amount |
|---|---|
| Kill | existing kill reward |
| Zone capture | `MONEY_ZONE_CAPTURE` ($500) in `zones_core.pwn` |
| Season event won by your clan (participants) | `EV_MONEY_HOURLY` / `EV_MONEY_MINI` ($3000) or `EV_MONEY_CANON` ($6000) |

## Perks

Files: `modules/systems/player/perks.pwn` (catalog, cycle, progress, purchase, loadout, commands), `perks_effects.pwn` (gameplay effects), `modules/systems/ui/perks_cef.pwn` (panel). CEF view: `server/cef/webviews/perks/`; preview with `/?demo=perks` in the dev server.

- **Cycle:** all progress, purchases and slots belong to the open row of `perk_cycles`. Winning a canonical event (`OnSeasonCanonWon`) or `/tperksreset` closes it and opens a new one.
- **Active perks:** a requirement inside the cycle (kills, zone captures, or season events won by your clan while you took part; canonical events do not count) makes the perk available, then it is bought with personal money. Up to `PERK_SLOTS` (3) are equipped.
- **Passive perks:** free, no slot, applied while their condition holds. The panel shows ACTIVA / INACTIVA.
- **Loadout changes:** only during `PERK_SWAP_WINDOW_SECS` (15 s) after spawning; opening the panel inside that window keeps it open up to `PERK_SWAP_MAX_SECS` (60 s) from spawn. Blocked while a canonical event runs (`OnSeasonCanonRunning`). Buying is always allowed.
- **Ability key:** Punisher uses `PERK_ABILITY_KEY` (`KEY_CTRL_BACK`, H on foot) because `KEY_YES` opens the backpack.
- The catalog is seeded with `INSERT IGNORE` and read from `perk_defs` at boot, so requirements and prices can be tuned in the database (restart to apply). Effects are hardcoded per key.

| Key | Branch | Requirement | Price | Effect |
|---|---|---|---|---|
| `cali` | combat | 15 kills | $6000 | knife damage x2 |
| `john_wick` | combat | 30 kills | $10000 | pistols +30%, other firearms -15% |
| `adrenalina` | combat | 25 kills | $9000 | +20 HP per kill |
| `caitlyn` | combat | 40 kills | $14000 | sniper +25% |
| `carronero` | combat | 10 kills | $5000 | ammo for the current weapon on kill |
| `wolverine` | survival | 5 captures | $12000 | still and unhurt for 4 s: +2 HP/s |
| `human_torch` | survival | 3 captures | $6000 | fire immunity |
| `iron_bones` | survival | 5 kills | $5000 | fall immunity |
| `kevlar` | survival | 4 captures | $8000 | +1 armour plate at spawn |
| `ultimo_aliento` | survival | 2 events | $15000 | below 20 HP: -40% damage for 5 s, 2 min cooldown |
| `punisher` | tactical | 4 events | $25000 | H: bullet immunity 15 s, 5 min cooldown |
| `anti_explosivos` | tactical | 3 events | $20000 | immunity to C4, airstrike, mortar and explosives |
| `sanador` | tactical | 6 captures | $7000 | `/curar` also gives 25 armour |
| `manada` | passive | 5+ active clan members online | free | spawn with 120 max HP |
| `territorio` | passive | inside a zone owned by your clan | free | +1 HP every 3 s |
| `lobo_solitario` | passive | no clan mate within 60 m | free | +10% damage dealt |

Tables:

| Table | Purpose |
|---|---|
| `perk_defs` | catalog: key, name, description, branch, kind, unlock type and amount, price, order |
| `perk_cycles` | cycle history: start, end, canonical event that ended it (NULL for `/tperksreset`) |
| `perk_progress` | per cycle and account: kills, captures, events won, slots 1-3 |
| `perk_unlocks` | per cycle and account: bought perk, price paid, date |

CEF events: server emits `perks:menu(json)`, `perks:notice(text)` and `perks:close`; the view emits `perks:ready`, `perks:close`, `perks:buy(key)`, `perks:equip("slot|key")` and `perks:unequip(slot)`. Every action is validated again in Pawn.

## Test content

`server/scriptfiles/season/seed_test.sql` loads a 2-chapter draft season with placeholder lore, one intel document with fragments, four pool documents (two transmissions, two minor intel), one spot of each event type per boundary (approximate coordinates, suffix "(prueba)"), branches and cinematics. Start the gamemode once so the tables exist, run the file in Adminer (or `mysql < seed_test.sql`), then `/ttemporadas` and `/tiniciar <id>`. The intel document is `INT-101`; its third fragment points to `int101_aerea.png` in `ODI_IMAGE_DIR`.

## Phases

1. Season core: tables, bridge, state, `/temporada`, `/tiniciar`, `/tcerrar`, `/trecargar`.
2. ODI with the initial lore.
3. Full ODI: fragments, access, watermark, views log, images.
4. Influence and ranking.
5. Chapter resolution and branches.
6. Cinematics and a full 2-chapter test season driven only by data.

Each phase: compile without new warnings, check that without an active season the server behaves as before, then commit.

## Known pitfalls

- `state` is a reserved word in Pawn; string ternaries with different sizes fail, use if/else.
- One checkpoint and one race checkpoint per player: the truck event uses the race checkpoint of the driver (the mortar uses the normal checkpoint).
- Player map icon slots 0-99 are taken by the marker, airdrops and zones; events use gang zones and vehicle objective markers instead.
- MySQL queries queued on the same connection run in order; chapter resolution relies on it.
- Old Chromium in CEF: no optional chaining in hand-written JS; the Vite build targets `chrome100`.
- Text encoding: keep content ASCII-safe until UTF-8 end to end is verified in game; chunks never split a UTF-8 sequence.
