#include <pp-hooks>

new Float:ExtractPoints[][4] =
{
    { 0, 4000.0, 500.0, 20.0 },
    { 1, 4050.0, 550.0, 22.0 },
    { 2, 4100.0, 600.0, 25.0 }
};

stock InitRaidExtractions()
{
    for (new i; i < sizeof(ExtractPoints); i++)
    {
        new Float:x = ExtractPoints[i][1];
        new Float:y = ExtractPoints[i][2];
        new Float:z = ExtractPoints[i][3];
        new Float:size = 5.0;
        CreateDynamicCP(x, y, z, size, -1, -1, -1, -1, -1, -1);
    }
    return 1;
}