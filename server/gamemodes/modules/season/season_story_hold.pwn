#include <pp-hooks>

// Hold: no object. Staff closes the fight with /evento ganar.
// The bunker opens its gate before the fight, using the saved object point.

#define STORY_DOOR_MODEL                (19912)

public StoryHold_Start()
{
    if (!gStoryHasObj || strcmp(gStoryCode[gStoryIndex], "bunker", true) != 0)
        return 0;

    gStoryDoor = _:CreateDynamicObject(STORY_DOOR_MODEL, gStoryObjX, gStoryObjY, gStoryObjZ, 0.0, 0.0, gStoryObjA, gStoryObjWorld, gStoryObjInterior);
    MoveDynamicObject(gStoryDoor, gStoryObjX + 8.0, gStoryObjY, gStoryObjZ, 2.0);
    Season_MsgAll("La puerta del bunker se abre.");
    printf("[story] bunker door opened");
    return 1;
}

public StoryHold_Stop()
{
    if (gStoryDoor != -1 && IsValidDynamicObject(gStoryDoor))
        DestroyDynamicObject(gStoryDoor);
    gStoryDoor = -1;
    return 1;
}
