CMD:sound(playerid, params[])
{
    new soundid;
    if (sscanf(params, "d", soundid))
        return SendWZMessage(playerid, COLOR_CRIMSON, "Uso: /sound [id]");

    if (soundid < 0)
        return SendWZMessage(playerid, COLOR_CRIMSON, "El sound id no puede ser negativo.");

    PlayerPlaySound(playerid, soundid, 0.0, 0.0, 0.0);

    new message[64];
    format(message, sizeof(message), "PlayerPlaySound id %d", soundid);
    SendWZMessage(playerid, COLOR_GREEN, message);
    return 1;
}
