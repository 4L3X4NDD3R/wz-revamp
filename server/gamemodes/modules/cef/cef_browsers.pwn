// Single Overlay2D browser per player; auth/backpack are React views inside it.
#define BROWSER_UI          (1)

// Legacy aliases (same instance) - remove once all call sites use BROWSER_UI.
#define BROWSER_AUTH        BROWSER_UI
#define BROWSER_BACKPACK    BROWSER_UI

#define CEF_UI_URL          "http://cef/ui/index.html"

// Enable in gm.pwn: #define CEF_AUTH_DEV  (requires Vite on :5173 for webviews/ui)
#if defined CEF_AUTH_DEV
    #define CEF_UI_DEV_URL  "http://localhost:5173/"
    #define CEF_AUTH_DEV_URL CEF_UI_DEV_URL
#endif

#define CEF_AUTH_URL        CEF_UI_URL
#define CEF_BACKPACK_URL    CEF_UI_URL

enum E_AUTH_MODE
{
    AUTH_MODE_NONE = 0,
    AUTH_MODE_LOGIN,
    AUTH_MODE_REGISTER
};

forward CefAuth_SetMode(playerid, E_AUTH_MODE:mode);
forward CefAuth_ShowError(playerid, const message[], attemptsLeft = -1);
forward CefAuth_Close(playerid);
forward CefAuth_HoldNativeClassUi(playerid);
forward CefAuth_TryOpen(playerid);
forward CefAuth_TryOpenWhenReady(playerid);
forward bool:CefAuth_IsPending(playerid);
forward CefAuth_OnClientD3DReady(playerid);
forward CefAuth_OnReady(playerid);
forward CefAuth_OnBrowserCreated(playerid, browserid, bool:success, E_CEF_CREATE_STATUS:code, const reason[]);

forward bool:Cef_IsPlayerReady(playerid);
forward bool:Cef_IsBrowserLive(playerid);
forward bool:Cef_IsUiReady(playerid);
forward Cef_EnsureBrowser(playerid);
forward Cef_ShowBrowser(playerid, bool:overlay_auth);
forward Cef_ResetUiReady(playerid);
forward Cef_HideBrowser(playerid, bool:restore_hud);
forward Cef_DestroyBrowserForPlayer(playerid);
forward CefBackpack_Hide(playerid);
forward bool:CefBackpack_IsUiActive(playerid);
forward CefBackpack_OnBrowserCreated(playerid, browserid, bool:success, E_CEF_CREATE_STATUS:code, const reason[]);

forward CefClass_Open(playerid);
forward CefClass_Hide(playerid);
forward CefClass_ForceHide(playerid);
forward bool:CefClass_IsUiActive(playerid);
forward CefClass_OnBrowserCreated(playerid, browserid, bool:success, E_CEF_CREATE_STATUS:code, const reason[]);

forward CefTops_Hide(playerid);
forward bool:CefTops_IsUiActive(playerid);
forward CefStats_Hide(playerid);
forward bool:CefStats_IsUiActive(playerid);
forward CefStats_Open(playerid, targetid);

forward CefCallingCard_ShowToast(viewerid, subjectid);
forward CefCallingCard_HideToast(playerid);
forward CefCallingCard_OpenMenu(playerid);
forward CefCallingCard_OpenAdminMenu(playerid);
forward CefCallingCard_HideMenu(playerid);
forward bool:CefCallingCard_IsMenuActive(playerid);
forward bool:CefCallingCard_IsToastActive(playerid);
forward bool:CallingCards_IsAdminBrowse(playerid);
forward CallingCards_SetAdminBrowse(playerid, bool:enabled);

forward CallingCards_TryUnlockAll(playerid);
forward CallingCards_LoadPlayer(playerid);
forward CallingCards_LoadDefs();
forward CallingCards_OnMoneyChanged(playerid);
forward CallingCards_NoteWeaponKill(playerid, weaponid);
forward CallingCards_AdminEquip(playerid, const key[]);
forward CallingCards_FindIndex(const key[]);
forward CallingCards_Equip(playerid, const key[]);
forward CallingCards_GetDisplayName(const key[], output[], len);

forward Perks_CreateTables();
forward Perks_LoadPlayer(playerid);
forward Perks_OnCombatKill(killerid, victimid, weapon);
forward Perks_OnCapture(playerid);
forward Perks_OnHealGiven(healerid, targetid);
forward bool:Perks_IsExplosiveImmune(playerid);
forward Economy_GiveMoney(playerid, amount);
forward CefPerks_Hide(playerid);
forward bool:CefPerks_IsUiActive(playerid);
