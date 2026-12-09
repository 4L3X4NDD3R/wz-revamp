#include <pp-hooks>

// Alive: an actor has to reach the drop. If the actor dies, there is no winner.

#define STORY_ACTOR_SKIN                (253)
#define STORY_ACTOR_STEP                (3.0)
#define STORY_ESCORT_DIST               (25.0)

public StoryAlive_Start()
{
    gStoryActorHp = 100.0;
    gStoryEscort = INVALID_PLAYER_ID;
    gStoryActor = CreateActor(STORY_ACTOR_SKIN, gStoryObjX, gStoryObjY, gStoryObjZ, gStoryObjA);
    if (gStoryActor == INVALID_ACTOR_ID)
    {
        printf("[story] actor create failed");
        return 0;
    }
    SetActorInvulnerable(gStoryActor, false);
    SetActorHealth(gStoryActor, gStoryActorHp);
    printf("[story] actor %d", gStoryActor);
    return 1;
}

public StoryAlive_Stop()
{
    if (gStoryActor != INVALID_ACTOR_ID)
        DestroyActor(gStoryActor);
    gStoryActor = INVALID_ACTOR_ID;
    gStoryEscort = INVALID_PLAYER_ID;
    return 1;
}

stock StoryAlive_Nearest()
{
    new nearest = INVALID_PLAYER_ID;
    new Float:best = STORY_ESCORT_DIST;
    for (new i = 0; i < MAX_PLAYERS; i++)
    {
        if (!Season_IsLogged(i) || Season_ClanId(i) <= 0)
            continue;
        if (IsPlayerInAnyVehicle(i) || GetPlayerInterior(i) != 0)
            continue;
        new Float:dist = GetPlayerDistanceFromPoint(i, gStoryObjX, gStoryObjY, gStoryObjZ);
        if (dist < best)
        {
            best = dist;
            nearest = i;
        }
    }
    return nearest;
}

public StoryAlive_Tick()
{
    if (gStoryActor == INVALID_ACTOR_ID || gStoryActorHp <= 0.0)
        return 0;

    new escort = StoryAlive_Nearest();
    if (escort != INVALID_PLAYER_ID)
    {
        gStoryEscort = escort;
        new Float:px, Float:py, Float:pz;
        GetPlayerPos(escort, px, py, pz);
        new Float:dx = px - gStoryObjX;
        new Float:dy = py - gStoryObjY;
        new Float:dist = floatsqroot((dx * dx) + (dy * dy));
        if (dist > 4.0)
        {
            gStoryObjX += (dx / dist) * STORY_ACTOR_STEP;
            gStoryObjY += (dy / dist) * STORY_ACTOR_STEP;
            gStoryObjZ = pz;
            SetActorPos(gStoryActor, gStoryObjX, gStoryObjY, gStoryObjZ);
        }
    }

    if (gStoryActor != INVALID_ACTOR_ID)
        SetActorFacingAngle(gStoryActor, gStoryDropA);

    if (gStoryDropInterior != 0)
    {
        if (gStoryEscort != INVALID_PLAYER_ID && IsPlayerConnected(gStoryEscort)
            && GetPlayerInterior(gStoryEscort) == gStoryDropInterior
            && GetPlayerVirtualWorld(gStoryEscort) == gStoryDropWorld
            && IsPlayerInRangeOfPoint(gStoryEscort, STORY_DROP_DIST, gStoryDropX, gStoryDropY, gStoryDropZ))
            return Story_Win(Season_ClanId(gStoryEscort));
        return 1;
    }

    new Float:adx = gStoryDropX - gStoryObjX;
    new Float:ady = gStoryDropY - gStoryObjY;
    if (floatsqroot((adx * adx) + (ady * ady)) <= STORY_DROP_DIST)
    {
        new clanid = (gStoryEscort != INVALID_PLAYER_ID) ? Season_ClanId(gStoryEscort) : 0;
        if (clanid > 0)
            return Story_Win(clanid);
    }
    return 1;
}

hook OnPlayerGiveDamageActor(playerid, damaged_actorid, Float:amount, WEAPON:weaponid, bodypart)
{
    #pragma unused playerid, weaponid, bodypart
    if (gStoryPhase != STORY_FIGHT || damaged_actorid != gStoryActor)
        return 1;
    gStoryActorHp -= amount;
    if (gStoryActorHp < 0.0)
        gStoryActorHp = 0.0;
    SetActorHealth(gStoryActor, gStoryActorHp);
    if (gStoryActorHp <= 0.0)
        Story_NoWinner("El objetivo murio. No hay ganador.");
    return 1;
}
