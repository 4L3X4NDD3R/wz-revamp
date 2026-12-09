// High value target: a surrendered actor. A clan must hold its position without rivals
// for EV_HVT_HOLD_SECS in a row to extract the information.

forward Hvt_DestroyActor(actorid);

new gEvActor = INVALID_ACTOR_ID;

stock Hvt_Begin()
{
    gEvActor = CreateActor(EV_HVT_SKIN, gEvX, gEvY, gEvZ, gEvA);
    if (gEvActor == INVALID_ACTOR_ID)
        return 0;

    SetActorInvulnerable(gEvActor, true);
    ApplyActorAnimation(gEvActor, "PED", "handsup", 4.1, false, false, false, true, 0);
    if (!Event_ShowZone())
        return 0;
    return 1;
}

stock Hvt_Tick()
{
    new winner = Event_HoldTick(EV_HVT_RADIUS, EV_HVT_HOLD_SECS, false);
    if (winner > 0)
        Event_Win(winner);
    return 1;
}

stock Hvt_Cleanup(bool:won)
{
    if (gEvActor == INVALID_ACTOR_ID)
        return 1;

    if (won)
    {
        ApplyActorAnimation(gEvActor, "PED", "cower", 4.1, true, false, false, false, 0);
        SetTimerEx("Hvt_DestroyActor", 3000, false, "i", gEvActor);
    }
    else
        DestroyActor(gEvActor);
    gEvActor = INVALID_ACTOR_ID;
    return 1;
}

public Hvt_DestroyActor(actorid)
{
    if (IsValidActor(actorid))
        DestroyActor(actorid);
    return 1;
}
