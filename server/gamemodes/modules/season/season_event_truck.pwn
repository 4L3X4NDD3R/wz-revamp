// Armored truck: any clan member can drive it to the drop point. Everyone sees it as an
// objective on the radar; only the driver sees the drop checkpoint. Destroyed truck = failed event.

new gEvVehicle = INVALID_VEHICLE_ID;
new gEvCpPlayer = INVALID_PLAYER_ID;

stock Truck_Begin()
{
    gEvVehicle = CreateVehicle(EV_TRUCK_MODEL, gEvX, gEvY, gEvZ, gEvA, 1, 1, -1);
    if (gEvVehicle == INVALID_VEHICLE_ID)
        return 0;

    SetVehicleHealth(gEvVehicle, EV_TRUCK_HEALTH);
    SetVehicleNumberPlate(gEvVehicle, "ODI");
    foreach (new i : Player)
        SetVehicleParamsForPlayer(gEvVehicle, i, true, false);
    return 1;
}

stock Truck_Driver()
{
    foreach (new i : Player)
    {
        if (GetPlayerState(i) == PLAYER_STATE_DRIVER && GetPlayerVehicleID(i) == gEvVehicle)
            return i;
    }
    return INVALID_PLAYER_ID;
}

stock Truck_Tick()
{
    if (gEvVehicle == INVALID_VEHICLE_ID || !IsValidVehicle(gEvVehicle))
    {
        gEvVehicle = INVALID_VEHICLE_ID;
        Event_End("expired", "El camion blindado se perdio. Evento fallido.");
        return 1;
    }

    new driver = Truck_Driver();
    new driverClan = 0;
    if (driver != INVALID_PLAYER_ID)
        driverClan = Season_ClanId(driver);

    if (driver != gEvCpPlayer)
    {
        if (gEvCpPlayer != INVALID_PLAYER_ID && IsPlayerConnected(gEvCpPlayer))
            DisablePlayerRaceCheckpoint(gEvCpPlayer);
        gEvCpPlayer = driver;

        if (driver != INVALID_PLAYER_ID)
        {
            SetPlayerRaceCheckpoint(driver, CP_TYPE_GROUND_FINISH, gEvDestX, gEvDestY, gEvDestZ,
                gEvDestX, gEvDestY, gEvDestZ, EV_TRUCK_DEST_RADIUS);
            if (driverClan > 0)
                Season_Msg(driver, "Lleva el camion blindado al punto marcado.");
            else
                Season_Msg(driver, "Necesitas un clan para entregar el camion.");
        }
    }

    if (driverClan == 0)
        return 1;

    new Float:vx, Float:vy, Float:vz;
    GetVehiclePos(gEvVehicle, vx, vy, vz);
    foreach (new i : Player)
    {
        if (Season_ClanId(i) != driverClan || !Season_CanJoinEvent(i))
            continue;
        if (GetPlayerVehicleID(i) == gEvVehicle || IsPlayerInRangeOfPoint(i, EV_TRUCK_ESCORT_RADIUS, vx, vy, vz))
            gEvParticipant[i] = true;
    }

    if (GetVehicleDistanceFromPoint(gEvVehicle, gEvDestX, gEvDestY, gEvDestZ) <= EV_TRUCK_DEST_RADIUS)
        Event_Win(driverClan);
    return 1;
}

stock Truck_Cleanup()
{
    if (gEvCpPlayer != INVALID_PLAYER_ID && IsPlayerConnected(gEvCpPlayer))
        DisablePlayerRaceCheckpoint(gEvCpPlayer);
    gEvCpPlayer = INVALID_PLAYER_ID;

    if (gEvVehicle != INVALID_VEHICLE_ID)
    {
        if (IsValidVehicle(gEvVehicle))
            DestroyVehicle(gEvVehicle);
        gEvVehicle = INVALID_VEHICLE_ID;
    }
    return 1;
}

stock Truck_OnVehicleDeath(vehicleid)
{
    if (gEvType != EV_TYPE_TRUCK || vehicleid != gEvVehicle || gEvVehicle == INVALID_VEHICLE_ID)
        return 0;
    Event_End("expired", "El camion blindado fue destruido. Evento fallido.");
    return 1;
}

stock Truck_OnStreamIn(vehicleid, forplayerid)
{
    if (gEvType == EV_TYPE_TRUCK && vehicleid == gEvVehicle && gEvVehicle != INVALID_VEHICLE_ID)
        SetVehicleParamsForPlayer(vehicleid, forplayerid, true, false);
    return 1;
}

stock Truck_OnPlayerLeave(playerid)
{
    if (gEvCpPlayer == playerid)
        gEvCpPlayer = INVALID_PLAYER_ID;
    return 1;
}
