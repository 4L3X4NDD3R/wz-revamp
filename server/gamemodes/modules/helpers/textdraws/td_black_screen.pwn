#include <pp-hooks>

new Text:black_screen;

hook OnGameModeInit()
{
    // Solid box instead of LD_SPAC:black. The sprite paints white when its txd
    // is not loaded yet (common during class-select / pre-spawn auth).
    black_screen = TextDrawCreate(-20.0, -20.0, "_");
    TextDrawLetterSize(black_screen, 0.0, 50.0);
    TextDrawTextSize(black_screen, 700.0, 0.0);
    TextDrawAlignment(black_screen, 1);
    TextDrawColor(black_screen, 0);
    TextDrawUseBox(black_screen, 1);
    TextDrawBoxColor(black_screen, 0x000000FF);
    TextDrawSetShadow(black_screen, 0);
    TextDrawSetOutline(black_screen, 0);
    TextDrawFont(black_screen, 1);
    return 1;
}

hook OnGameModeExit()
{
    TextDrawDestroy(black_screen);
    return 1;
}
