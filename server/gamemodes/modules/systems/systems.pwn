forward GetActiveBoundaryID();
forward GetNoClanSpawnForBoundary(boundaryID, &Float:x, &Float:y, &Float:z, &Float:angle);
forward bool:IsPlayerInOwnVehicleZone(playerid);
forward ReloadZonesForActiveBoundary(previousBoundaryID);
forward ReloadPickupsForActiveBoundary();
forward ShowZonesToPlayer(playerid);

#include "modules/systems/systems_core.pwn"
#include "modules/systems/systems_combat.pwn"
#include "modules/systems/systems_social.pwn"
#include "modules/systems/systems_player.pwn"
#include "modules/systems/systems_content.pwn"
#include "modules/systems/systems_world.pwn"
