// Custom map objects (models/wzm_*.dff + one shared .txd per map), registered at
// boot so 0.3.DL downloads them on connect. Every player downloads every model,
// whatever county is active: keep this list to pieces GTA doesn't have.
//
// Ids: -4001 downwards (clan weapons use -2000 - id, custom vehicles -3000 - id).
// Files are prepared with server/scripts/maps/custom_objects.py (collision
// embedded in the dff, unused vertices dropped, one TXD with mipmaps); see the
// wz-maps skill.

// Shown if a download fails: a plain SA-MP wall, like the other custom models.
#define MAPS_MODEL_FALLBACK     (19379)

static stock Maps_AddModel(modelid, const name[], const txd[])
{
    new dff_file[48], txd_file[48];
    format(dff_file, sizeof dff_file, "%s.dff", name);
    format(txd_file, sizeof txd_file, "%s.txd", txd);
    if (!AddSimpleModel(-1, MAPS_MODEL_FALLBACK, modelid, dff_file, txd_file))
    {
        printf("[maps] could not register model %d (%s, missing in models/?)", modelid, name);
        return 0;
    }
    return 1;
}

stock Maps_RegisterModels()
{
    new n = 0;
    // No custom map objects right now (the ChAES was taken out, nov 2026).
    #pragma unused Maps_AddModel
    printf("[maps] registered %d custom models", n);
    return n;
}
