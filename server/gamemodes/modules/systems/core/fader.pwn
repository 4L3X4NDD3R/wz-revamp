#include <pp-hooks>

#include <fader>
hook OnPlayerSpawn(playerid)
{
    // Pone la pantalla completamente negra (ARGB)
    SetPlayerScreenColour(playerid, 0x000000FF);

    // Hace un fade hacia transparente en 5 segundos (5000 ms)
    FadePlayerScreenColour(playerid, 0x00000000, 1000, 5);

    return 1;
}