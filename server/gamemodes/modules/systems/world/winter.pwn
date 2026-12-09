#include <pp-hooks>

#include <winteredition>

// Winter effects are now automatically controlled by the weather system
// Commands removed - effects activate based on weather type
// Snow cap (gorro) has been completely removed

hook OnPlayerConnect(playerid)
{
    // Remove snow cap if it was previously active (cleanup)
    if(Winter_GetSnowCapStatus(playerid))
    {
        Winter_SetSnowCapStatus(playerid);
    }
    return 1;
}