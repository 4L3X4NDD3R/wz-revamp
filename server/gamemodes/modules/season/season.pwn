// Seasons and ODI terminal. See docs/PLAN_TEMPORADAS.md.
// Without an active season every hook returns early and no timer or query runs.

forward bool:Odi_IsOpen(playerid);
forward bool:Cine_IsWatching(playerid);
forward bool:Cine_CanWatch(playerid);

#include "modules/season/season_config.pwn"
#include "modules/season/season_bridge.pwn"
#include "modules/season/season_db.pwn"
#include "modules/season/season_core.pwn"
#include "modules/season/season_preseason.pwn"
#include "modules/season/season_economy.pwn"
#include "modules/season/season_cinematic.pwn"
#include "modules/season/season_odi.pwn"
#include "modules/season/season_event.pwn"
#include "modules/season/season_event_signal.pwn"
#include "modules/season/season_event_truck.pwn"
#include "modules/season/season_event_hvt.pwn"
#include "modules/season/season_manual.pwn"
#include "modules/season/season_state.pwn"
#include "modules/season/season_cmds.pwn"
#include "modules/season/season_story.pwn"
#include "modules/season/season_story_carry.pwn"
#include "modules/season/season_story_hold.pwn"
#include "modules/season/season_story_alive.pwn"
