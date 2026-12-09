stock SendWZMessage(playerid, colorid, const text[])
{
    format(szString2, sizeof(szString2), "[WZ] {FFFFFF}%s", text);
    SendClientMessage(playerid, colorid, szString2);
    return 1;
}
