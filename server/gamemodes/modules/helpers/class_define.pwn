#if !defined _CLASSES_INC
#define _CLASSES_INC

/* ????? Enum de clases ????? */
enum E_CLASSES
{
    CLASS_NONE = 0,
    CLASS_ASSAULT,
    CLASS_SUPPORT,
    CLASS_ANTIAIR,
    CLASS_ANTITANK,
    CLASS_ENGINEER,
    CLASS_SNIPER,
    CLASS_PILOT,
    CLASS_PILOT_TRANSPORT,
    CLASS_MAX             // ? total
};

#define MAX_CLASS_WEAPONS 8  // mismo tamaño en TODAS las filas

/*  ClassWeaponAmmo[clase][indice][0] = weaponid
 *  ClassWeaponAmmo[clase][indice][1] = tope munición
 */
new const ClassWeaponAmmo[CLASS_MAX][MAX_CLASS_WEAPONS][2] =
{

    /* ????????? CLASS_NONE ????????? */
    { {0, 0}, {0, 0}, {0, 0}, {0, 0}, {0, 0}, {0, 0}, {0, 0}, {0, 0} },

    /* ????????? CLASS_ASSAULT ?????? */
    {   {WEAPON_M4, 200},
        {WEAPON_SILENCED, 240},
        {WEAPON_GRENADE, 2},
        {WEAPON_KNIFE, 1},
        {0, 0}, {0, 0}, {0, 0}, {0, 0}
    },

    /* ????????? CLASS_SUPPORT ?????? */
    {   {WEAPON_AK47, 300},
        {WEAPON_SILENCED, 120},
        {WEAPON_GRENADE, 4},
        {WEAPON_KNIFE, 1},
        {0, 0}, {0, 0}, {0, 0}, {0, 0}
    },

    /* ????????? CLASS_ANTIAIR ?????? */
    {   {WEAPON_AK47, 200},
        {WEAPON_MINIGUN, 10000},
        {WEAPON_SILENCED, 120},
        {WEAPON_GRENADE, 2},
        {WEAPON_KNIFE, 1},
        {0, 0}, {0, 0}, {0, 0}
    },

    /* ????????? CLASS_ANTITANK ????? */
    {   {WEAPON_AK47, 200},
        {WEAPON_ROCKETLAUNCHER, 10},
        {WEAPON_SILENCED, 120},
        {WEAPON_GRENADE, 2},
        {WEAPON_KNIFE, 1},
        {0, 0}, {0, 0}, {0, 0}
    },

    /* ????????? CLASS_ENGINEER ????? */
    {   {WEAPON_SHOTGUN, 35},
        {WEAPON_SILENCED, 240},
        {WEAPON_GRENADE, 2},
        {WEAPON_KNIFE, 1},
        {0, 0}, {0, 0}, {0, 0}, {0, 0}
    },

    /* ????????? CLASS_SNIPER ??????? */
    {   {WEAPON_SNIPER, 20},
        {WEAPON_MP5, 120},
        {WEAPON_KNIFE, 1},
        {0, 0}, {0, 0}, {0, 0}, {0, 0}, {0, 0}
    },

    /* ????????? CLASS_PILOT ???????? */
    {   {WEAPON_MP5, 150},
        {WEAPON_SILENCED, 240},
        {0, 0}, {0, 0}, {0, 0}, {0, 0}, {0, 0}, {0, 0}
    },

    /* CLASS_PILOT_TRANSPORT (same loadout as pilot) */
    {   {WEAPON_MP5, 150},
        {WEAPON_SILENCED, 240},
        {0, 0}, {0, 0}, {0, 0}, {0, 0}, {0, 0}, {0, 0}
    }
};

/* true = class can only be selected when SpecialtiesEnabled (e.g. combat pilot, sniper, engineer) */
new bool:ClassRequiresSpecialties[CLASS_MAX] =
{
    false,  // CLASS_NONE
    false,  // CLASS_ASSAULT
    false,  // CLASS_SUPPORT
    false,  // CLASS_ANTIAIR
    false,  // CLASS_ANTITANK
    true,   // CLASS_ENGINEER
    true,   // CLASS_SNIPER
    true,   // CLASS_PILOT
    false   // CLASS_PILOT_TRANSPORT
};

/* ??? Helper para obtener el tope de munición ??? */
stock GetMaxAmmo(E_CLASSES:cl, weaponid)
{
    for (new i = 0; i < MAX_CLASS_WEAPONS; i++)
    {
        if (ClassWeaponAmmo[cl][i][0] == weaponid)
            return ClassWeaponAmmo[cl][i][1];
    }
    return 0;
}

#endif
