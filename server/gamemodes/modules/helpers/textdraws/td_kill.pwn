#include <pp-hooks>

new PlayerText:TD_EnemyDown[MAX_PLAYERS][3];
new PlayerText:TD_KillPrize[MAX_PLAYERS];


hook OnPlayerConnect(playerid)
{
    TD_EnemyDown[playerid][0] = CreatePlayerTextDraw(playerid, 95.000000, 250.000000, "_");
    PlayerTextDrawFont(playerid, TD_EnemyDown[playerid][0], 1);
    PlayerTextDrawLetterSize(playerid, TD_EnemyDown[playerid][0], 0.654166, 5.099983);
    PlayerTextDrawTextSize(playerid, TD_EnemyDown[playerid][0], 156.500000, 136.500000);
    PlayerTextDrawSetOutline(playerid, TD_EnemyDown[playerid][0], 1);
    PlayerTextDrawSetShadow(playerid, TD_EnemyDown[playerid][0], 0);
    PlayerTextDrawAlignment(playerid, TD_EnemyDown[playerid][0], 2);
    PlayerTextDrawColor(playerid, TD_EnemyDown[playerid][0], -1);
    PlayerTextDrawBackgroundColor(playerid, TD_EnemyDown[playerid][0], 255);
    PlayerTextDrawBoxColor(playerid, TD_EnemyDown[playerid][0], 135);
    PlayerTextDrawUseBox(playerid, TD_EnemyDown[playerid][0], 1);
    PlayerTextDrawSetProportional(playerid, TD_EnemyDown[playerid][0], 1);
    PlayerTextDrawSetSelectable(playerid, TD_EnemyDown[playerid][0], 0);

    TD_EnemyDown[playerid][1] = CreatePlayerTextDraw(playerid, 31.000000, 255.000000, "ENEMIGO ABATIDO");
    PlayerTextDrawFont(playerid, TD_EnemyDown[playerid][1], 2);
    PlayerTextDrawLetterSize(playerid, TD_EnemyDown[playerid][1], 0.341666, 1.750000);
    PlayerTextDrawTextSize(playerid, TD_EnemyDown[playerid][1], 475.000000, 72.500000);
    PlayerTextDrawSetOutline(playerid, TD_EnemyDown[playerid][1], 1);
    PlayerTextDrawSetShadow(playerid, TD_EnemyDown[playerid][1], 0);
    PlayerTextDrawAlignment(playerid, TD_EnemyDown[playerid][1], 1);
    PlayerTextDrawColor(playerid, TD_EnemyDown[playerid][1], -16776961);
    PlayerTextDrawBackgroundColor(playerid, TD_EnemyDown[playerid][1], 255);
    PlayerTextDrawBoxColor(playerid, TD_EnemyDown[playerid][1], 50);
    PlayerTextDrawUseBox(playerid, TD_EnemyDown[playerid][1], 0);
    PlayerTextDrawSetProportional(playerid, TD_EnemyDown[playerid][1], 1);
    PlayerTextDrawSetSelectable(playerid, TD_EnemyDown[playerid][1], 0);

    TD_EnemyDown[playerid][2] = CreatePlayerTextDraw(playerid, 31.000000, 255.000000, "ALIADO ABATIDO");
    PlayerTextDrawFont(playerid, TD_EnemyDown[playerid][2], 2);
    PlayerTextDrawLetterSize(playerid, TD_EnemyDown[playerid][2], 0.341666, 1.750000);
    PlayerTextDrawTextSize(playerid, TD_EnemyDown[playerid][2], 475.000000, 72.500000);
    PlayerTextDrawSetOutline(playerid, TD_EnemyDown[playerid][2], 1);
    PlayerTextDrawSetShadow(playerid, TD_EnemyDown[playerid][2], 0);
    PlayerTextDrawAlignment(playerid, TD_EnemyDown[playerid][2], 1);
    PlayerTextDrawColor(playerid, TD_EnemyDown[playerid][2], -16776961);
    PlayerTextDrawBackgroundColor(playerid, TD_EnemyDown[playerid][2], 255);
    PlayerTextDrawBoxColor(playerid, TD_EnemyDown[playerid][2], 50);
    PlayerTextDrawUseBox(playerid, TD_EnemyDown[playerid][2], 0);
    PlayerTextDrawSetProportional(playerid, TD_EnemyDown[playerid][2], 1);
    PlayerTextDrawSetSelectable(playerid, TD_EnemyDown[playerid][2], 0);

    TD_KillPrize[playerid] = CreatePlayerTextDraw(playerid, 43.000000, 274.000000, "+100$ +1 Score");
    PlayerTextDrawFont(playerid, TD_KillPrize[playerid], 3);
    PlayerTextDrawLetterSize(playerid, TD_KillPrize[playerid], 0.375000, 1.500000);
    PlayerTextDrawTextSize(playerid, TD_KillPrize[playerid], 400.000000, 17.000000);
    PlayerTextDrawSetOutline(playerid, TD_KillPrize[playerid], 1);
    PlayerTextDrawSetShadow(playerid, TD_KillPrize[playerid], 0);
    PlayerTextDrawAlignment(playerid, TD_KillPrize[playerid], 1);
    PlayerTextDrawColor(playerid, TD_KillPrize[playerid], -1962934017);
    PlayerTextDrawBackgroundColor(playerid, TD_KillPrize[playerid], 255);
    PlayerTextDrawBoxColor(playerid, TD_KillPrize[playerid], 50);
    PlayerTextDrawUseBox(playerid, TD_KillPrize[playerid], 0);
    PlayerTextDrawSetProportional(playerid, TD_KillPrize[playerid], 1);
    PlayerTextDrawSetSelectable(playerid, TD_KillPrize[playerid], 0);
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    PlayerTextDrawDestroy(playerid, TD_EnemyDown[playerid][0]);
    PlayerTextDrawDestroy(playerid, TD_EnemyDown[playerid][1]);
    PlayerTextDrawDestroy(playerid, TD_EnemyDown[playerid][2]);
    PlayerTextDrawDestroy(playerid, TD_KillPrize[playerid]);
    return 1;
}

stock ShowEnemyDown(playerid, bool:enemy, prize = 100, scoreAmount = 1)
{
    new str[128];
    if (enemy)
    {
        PlayerTextDrawShow(playerid, TD_EnemyDown[playerid][0]);
        PlayerTextDrawShow(playerid, TD_EnemyDown[playerid][1]);
        format(str, sizeof str, "+%d$ +%d Score", prize, scoreAmount);
        PlayerTextDrawSetString(playerid, TD_KillPrize[playerid], str);
    }
    else
    {
        PlayerTextDrawShow(playerid, TD_EnemyDown[playerid][0]);
        PlayerTextDrawShow(playerid, TD_EnemyDown[playerid][2]);
        format(str, sizeof str, "-%d$ -%d Score", prize, scoreAmount);
        PlayerTextDrawSetString(playerid, TD_KillPrize[playerid], str);
    }
    PlayerTextDrawShow(playerid, TD_KillPrize[playerid]);

    SetTimerEx("HideEnemyDown", 3000, false, "dd", playerid, enemy);
}

forward HideEnemyDown(playerid, bool:enemy);
public HideEnemyDown(playerid, bool:enemy)
{
    if (enemy)
    {
        PlayerTextDrawHide(playerid, TD_EnemyDown[playerid][0]);
        PlayerTextDrawHide(playerid, TD_EnemyDown[playerid][1]);
    }
    else
    {
        PlayerTextDrawHide(playerid, TD_EnemyDown[playerid][0]);
        PlayerTextDrawHide(playerid, TD_EnemyDown[playerid][2]);
    }

    PlayerTextDrawHide(playerid, TD_KillPrize[playerid]);
}
