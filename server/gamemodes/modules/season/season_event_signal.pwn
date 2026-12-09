// Antenna signal: hold the area around the antenna. Progress accumulates per clan and
// pauses while two clans are inside. The winner receives the transmission in the ODI.

new gEvSignalObject = INVALID_STREAMER_ID;

stock Signal_Begin()
{
    gEvSignalObject = CreateDynamicObject(EV_SIGNAL_OBJECT_MODEL, gEvX, gEvY, gEvZ - 1.0, 0.0, 0.0, gEvA, 0, 0);
    if (!Event_ShowZone())
        return 0;
    return 1;
}

stock Signal_Tick()
{
    new winner = Event_HoldTick(EV_SIGNAL_RADIUS, EV_SIGNAL_HOLD_SECS, true);
    if (winner > 0)
        Event_Win(winner);
    return 1;
}

stock Signal_Cleanup()
{
    if (gEvSignalObject != INVALID_STREAMER_ID)
    {
        DestroyDynamicObject(gEvSignalObject);
        gEvSignalObject = INVALID_STREAMER_ID;
    }
    return 1;
}
