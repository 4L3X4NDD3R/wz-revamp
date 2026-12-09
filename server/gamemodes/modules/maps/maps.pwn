// Maps module. core.pwn holds the loading logic; each county file only creates
// its objects. Inside the county files CreateDynamicObject is redirected to
// Maps_CreateObject, so editor output can be pasted as is.
//
// Template for a county file:
//
//   stock Maps_LS_Load()
//   {
//       new tmpobjid;
//       tmpobjid = CreateDynamicObject(...);
//       SetDynamicObjectMaterial(tmpobjid, ...);
//       return 1;
//   }
//
//   stock Maps_LS_RemoveBuildings(playerid)
//   {
//       RemoveBuildingForPlayer(playerid, ...);
//       return 1;
//   }

#include "modules/maps/models.pwn"
#include "modules/maps/core.pwn"

#define CreateDynamicObject Maps_CreateObject

#include "modules/maps/global.pwn"
#include "modules/maps/ls.pwn"
#include "modules/maps/sf.pwn"
#include "modules/maps/lv.pwn"
#include "modules/maps/rc.pwn"
#include "modules/maps/tr.pwn"

#undef CreateDynamicObject
