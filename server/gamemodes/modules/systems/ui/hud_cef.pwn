// WZ HUD: health, armour, money, weapon, ammo and clock drawn by the CEF UI
// (cef/webviews/hud) instead of GTA's HUD, with the SERVER-SIDE values.
//
// weapon-config keeps its own health and armour (GetPlayerHealth / GetPlayerArmour
// return those, GTA's real ones are only a copy it pushes), so what the HUD shows is
// what the server really uses. While the WZ HUD is on, weapon-config's own red bar
// (a textdraw under the money) is turned off for that player.
//
// It is on for every player who has the WZ chat (UI browser live), from login: variant 1
// "Barra" (strip at the bottom centre). The other two proposals ("Placa" 2, "Cinta" 3) stay
// in the webview; admins (level 3) can try them with /hud 1|2|3, /hud 0 turns it off.
// Events (WZ shell): "hud:enable" variant, "hud:state" "hp|armour|money|weapon|ammo|hour|minute|speed|clip|score|veh|air|icon|bombs|vehicle health|vehicle max|vehicle name" (veh 3 = bomber; bombs = Rustler bombs left, -1 = no counter; icon = CRC32 of the clan variant's TXD, 0 = GTA's icon),
// "hud:air" "height*10|vertical speed*10", "hud:pilot" kind (0 not piloting, 1 plane, 2 helicopter; key hints), "hud:bomb" "kind|fall_ms" (bomb dropped), "hud:reload" "total_ms|remaining_ms", "hud:blocked" "kind|ms|min height".
// Only players with the WZ chat on (UI browser live) can have it, same as the chat.

#include <pp-hooks>

#define WZHUD_UPDATE_MS     (25)
#define WZHUD_DEFAULT       (1)
// WZ-UI command 12: the WZ HUD is on (1) / off (0): warzone.asi hides GTA's own HUD and
// starts reporting the magazine of the weapon in hand with RPC 229
// (u8 version 1, u8 weapon, u16 LE rounds loaded; hud_native.rs).
#define WZHUD_UI_CMD        (12)
#define WZHUD_CLIP_VERSION  (1)
// WZ-UI command 13: flight HUD for the local pilot: 0 off, 1 plane, 2 helicopter (the kind
// changes how far the marks may wander; clients that only know on/off treat 2 as on). warzone.asi draws the
// boresight W and the flight path marker natively every frame (flight_hud.rs). Sent from the
// HUD tick when the player starts / stops piloting an aircraft (driver seat only).
#define WZHUD_FLIGHT_CMD    (13)
const WZ_HUD_CLIP_RPC = 229;

new WzHudVariant[MAX_PLAYERS];
new WzHudLast[MAX_PLAYERS][192];
// Last magazine the client reported and the weapon it belongs to (-1 = nothing yet).
new WzHudClip[MAX_PLAYERS];
new WzHudClipWeapon[MAX_PLAYERS];

// Vehicle weapons (hunter.pwn, rhino.pwn write these from their packet handlers, arrays only):
// last valid shot (GetTickCount) and reload length in ms of [0] the Hunter's missile and [1] the
// Rhino's cannon, and the last time a shot was refused for being too low. The HUD turns them into
// "hud:reload" / "hud:blocked" events.
new WzHudShotAt[MAX_PLAYERS][2];
new WzHudShotTotal[MAX_PLAYERS][2];
new WzHudShotSeen[MAX_PLAYERS][2];
new WzHudBlockedAt[MAX_PLAYERS];
new WzHudBlockedSeen[MAX_PLAYERS];
// What the player drives now: weapon vehicle (1 Hunter, 2 Rhino) and aircraft (1 plane, 2 helicopter).
new WzHudVeh[MAX_PLAYERS];
new WzHudAir[MAX_PLAYERS];
// Flight HUD flag last sent to warzone.asi (-1 = resend on the next tick).
new WzHudFlight[MAX_PLAYERS];
// Why the last shot was refused (1 too low, 2 still reloading) and when the notice was last sent.
// Vehicle the player is in and the most health it has shown (1000, 2500 for aircraft / heavy ones,
// more if the server gave it more): the HUD's vehicle bar is drawn against that.
new WzHudVehId[MAX_PLAYERS];
new WzHudVehMax[MAX_PLAYERS];
// Name of that vehicle: the custom car's nickname or GTA's model name.
new WzHudVehName[MAX_PLAYERS][32];
new WzHudBlockedKind[MAX_PLAYERS];
// Height the refused weapon needs (Hunter 30 m, bombers 50 m), shown in the notice.
new WzHudBlockedMin[MAX_PLAYERS];
new WzHudBlockedSent[MAX_PLAYERS];
// Last height / vertical speed sent to a pilot and when ("hud:air"): the webview keeps moving the
// tape with that speed, so a new value is only sent when the real one drifts from the prediction.
new Float:WzHudAirAlt[MAX_PLAYERS];
new Float:WzHudAirVs[MAX_PLAYERS];
new WzHudAirAt[MAX_PLAYERS];

forward WzHud_Tick();

// The tick only runs while somebody has the HUD on. omp-cef calls OnCefReady / OnCefUiReady from its
// own network thread while the main thread keeps running timers; a 25 ms timer firing during that
// handshake crashed the server (BS_IgnoreBits in an IPacket handler, Array index out of bounds in a
// timer), so nothing of the HUD runs before the first login.
new WzHudTimer = 0;
stock WzHud_StartTimer()
{
    if (WzHudTimer == 0)
        WzHudTimer = SetTimer("WzHud_Tick", WZHUD_UPDATE_MS, true);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    WzHudVariant[playerid] = 0;
    WzHudLast[playerid][0] = '\0';
    WzHudClip[playerid] = -1;
    WzHudClipWeapon[playerid] = -1;
    for (new k = 0; k < 2; k++)
    {
        WzHudShotAt[playerid][k] = 0;
        WzHudShotTotal[playerid][k] = 0;
        WzHudShotSeen[playerid][k] = 0;
    }
    WzHudBlockedAt[playerid] = 0;
    WzHudBlockedSeen[playerid] = 0;
    WzHudVeh[playerid] = 0;
    WzHudAir[playerid] = 0;
    WzHudFlight[playerid] = 0;
    WzHudVehId[playerid] = 0;
    WzHudVehMax[playerid] = 1000;
    WzHudVehName[playerid][0] = '\0';
    WzHudBlockedKind[playerid] = 0;
    WzHudBlockedSent[playerid] = 0;
    WzHudAirAt[playerid] = 0;
    return 1;
}

// Natives and array writes only (Pawn.RakNet handler, see launcher_auth.pwn).
ICustomRPC:WZ_HUD_CLIP_RPC(playerid, BitStream:bs)
{
    new version = 0, weapon = 0, lo = 0, hi = 0;
    BS_ReadUint8(bs, version);
    if (version != WZHUD_CLIP_VERSION)
        return 1;
    BS_ReadUint8(bs, weapon);
    BS_ReadUint8(bs, lo);
    BS_ReadUint8(bs, hi);
    WzHudClipWeapon[playerid] = weapon;
    WzHudClip[playerid] = lo | (hi << 8);
    return 1;
}

stock WzHud_SendNativeFlag(playerid, bool:on)
{
    new BitStream:bs = BS_New();
    BS_WriteValue(bs,
        PR_UINT8, WZCMD_UI_VERSION,
        PR_UINT8, WZHUD_UI_CMD,
        PR_UINT8, on ? 1 : 0
    );
    PR_SendRPC(bs, playerid, WZCMD_UI_RPC);
    BS_Delete(bs);
    return 1;
}

// A bomb left the aircraft (bomb.pwn): centre notice "BOMBA LANZADA" counting down to the impact.
// kind 1 single bomb (Rustler), 2 cluster burst (Nevada); fall_ms = time until it hits the ground.
// Returns 1 when the HUD showed it, so the caller can skip its chat line. No tag, no forward (see CLAUDE.md).
stock WzHud_BombDropped(playerid, kind, fall_ms)
{
    if (WzHudVariant[playerid] <= 0 || !WzChat_IsOn(playerid))
        return 0;
    new payload[24];
    format(payload, sizeof payload, "%d|%d", kind, fall_ms);
    CEF_EmitEvent(playerid, BROWSER_UI, "hud:bomb", CEF_STR(payload));
    return 1;
}

// kind: 0 off, 1 plane, 2 helicopter (WzHud_AirKind).
stock WzHud_SendFlightFlag(playerid, kind)
{
    new BitStream:bs = BS_New();
    BS_WriteValue(bs,
        PR_UINT8, WZCMD_UI_VERSION,
        PR_UINT8, WZHUD_FLIGHT_CMD,
        PR_UINT8, kind
    );
    PR_SendRPC(bs, playerid, WZCMD_UI_RPC);
    BS_Delete(bs);
    return 1;
}

// 1 plane, 2 helicopter, 0 anything else (RC toys excluded).
stock WzHud_AirKind(model)
{
    switch (model)
    {
        case 460, 476, 511, 512, 513, 519, 520, 553, 577, 592, 593:
            return 1;
        case 417, 425, 447, 469, 487, 488, 497, 548, 563:
            return 2;
    }
    return 0;
}

// Turn the HUD on (variant 1-3) or off (0) for a player.
stock WzHud_Set(playerid, variant)
{
    if (variant < 0 || variant > 3)
        return 0;
    if (variant > 0 && !WzChat_IsOn(playerid))
        return 0;

    WzHudVariant[playerid] = variant;
    if (variant > 0)
        WzHud_StartTimer();
    WzHudLast[playerid][0] = '\0';
    WzHudClip[playerid] = -1;
    CEF_EmitEvent(playerid, BROWSER_UI, "hud:enable", CEF_INT(variant));
    // GTA's own HUD off while ours is on (needs warzone.asi with WZ-UI command 12).
    WzHud_SendNativeFlag(playerid, variant > 0);
    // Flight HUD: off with the HUD, re-evaluated by the tick when it comes back.
    if (variant == 0 && WzHudFlight[playerid] != 0)
        WzHud_SendFlightFlag(playerid, 0);
    WzHudFlight[playerid] = (variant > 0) ? -1 : 0;
    // weapon-config's own bar would sit on top of the new HUD.
    EnableHealthBarForPlayer(playerid, variant == 0);
    return 1;
}

// After a browser reload the shell lost its state.
stock WzHud_OnUiReady(playerid)
{
    if (WzHudVariant[playerid] <= 0)
        return 0;
    WzHudLast[playerid][0] = '\0';
    CEF_EmitEvent(playerid, BROWSER_UI, "hud:enable", CEF_INT(WzHudVariant[playerid]));
    WzHud_SendNativeFlag(playerid, true);
    WzHudFlight[playerid] = -1;
    return 1;
}

public WzHud_Tick()
{
    new active = 0;
    foreach (new playerid : Player)
    {
        if (WzHudVariant[playerid] <= 0)
            continue;
        active++;
        if (!WzChat_IsOn(playerid))
            continue;

        new Float:hp, Float:armour;
        GetPlayerHealth(playerid, hp);
        GetPlayerArmour(playerid, armour);

        new hour, minute, second;
        GetPlayerTime(playerid, hour, minute);
        #pragma unused second

        new speed = -1;
        new vehicleid = GetPlayerVehicleID(playerid);
        if (vehicleid != 0)
        {
            new Float:vx, Float:vy, Float:vz;
            GetVehicleVelocity(vehicleid, vx, vy, vz);
            speed = floatround(floatsqroot(vx * vx + vy * vy + vz * vz) * 180.0);
        }

        // The magazine only counts for the weapon it was reported for; -1 = unknown.
        new weapon = _:GetPlayerWeapon(playerid);
        new ammo = GetPlayerAmmo(playerid);
        new clip = (WzHudClipWeapon[playerid] == weapon) ? WzHudClip[playerid] : -1;
        if (clip > ammo)
            clip = ammo;

        // Hunter / Rhino weapon (driver only) and the aircraft the player is in (any seat).
        new model = (vehicleid != 0) ? GetVehicleModel(vehicleid) : 0;
        new veh = 0;
        if (GetPlayerState(playerid) == PLAYER_STATE_DRIVER)
        {
            if (model == 425)
                veh = 1;
            else if (model == 432)
                veh = 2;
            else if (model == 476 || model == 553)
                veh = 3;
        }
        new air = WzHud_AirKind(model);

        // Health of the vehicle (any seat), rounded to 5 so it only travels when it really changes.
        new vhp = -1;
        if (vehicleid != 0)
        {
            new Float:vh;
            GetVehicleHealth(vehicleid, vh);
            if (WzHudVehId[playerid] != vehicleid)
            {
                WzHudVehId[playerid] = vehicleid;
                WzHudVehMax[playerid] = (IsAircraft(model) || IsHeavyVehicle(model)) ? 2500 : 1000;
                // Defined later (custom_vehicles.pwn / spectate.pwn): no tag, no forward.
                if (CustomVehicles_HudName(vehicleid, WzHudVehName[playerid], 32) == 0)
                {
                    if (model >= 400 && model <= 611)
                        GetVehicleModelName(model, WzHudVehName[playerid], 32);
                    else
                        WzHudVehName[playerid][0] = '\0';
                }
            }
            new hpi = floatround(vh);
            if (hpi > WzHudVehMax[playerid])
                WzHudVehMax[playerid] = hpi;
            vhp = hpi - (hpi % 5);
            if (vhp < 0)
                vhp = 0;
        }
        else
            WzHudVehId[playerid] = 0;
        WzHudAir[playerid] = air;
        // Flight HUD (boresight / flight path, drawn by warzone.asi) for the pilot only.
        new flight = (GetPlayerState(playerid) == PLAYER_STATE_DRIVER) ? air : 0;
        if (flight != WzHudFlight[playerid])
        {
            WzHudFlight[playerid] = flight;
            WzHud_SendFlightFlag(playerid, flight);
            // Key hints on the left of the HUD (H flight marks, N bombs): only for the pilot.
            CEF_EmitEvent(playerid, BROWSER_UI, "hud:pilot", CEF_INT(flight));
        }
        if (air == 0)
            WzHudAirAt[playerid] = 0;
        else
            WzHud_AirUpdate(playerid, vehicleid);

        // Reload of the weapon in use: once per shot, or when the player gets in while it still reloads.
        if (veh == 1 || veh == 2)
        {
            new k = veh - 1;
            new at = WzHudShotAt[playerid][k];
            if (at != 0)
            {
                new remaining = WzHudShotTotal[playerid][k] - (GetTickCount() - at);
                if (remaining > 0 && (at != WzHudShotSeen[playerid][k] || WzHudVeh[playerid] != veh))
                {
                    new reload[24];
                    format(reload, sizeof reload, "%d|%d", WzHudShotTotal[playerid][k], remaining);
                    CEF_EmitEvent(playerid, BROWSER_UI, "hud:reload", CEF_STR(reload));
                    printf("[hud] reload sent to %d: %s", playerid, reload);
                }
                WzHudShotSeen[playerid][k] = at;
            }
        }
        WzHudVeh[playerid] = veh;

        // A shot refused for being too low: a short notice in the middle of the screen.
        if (WzHudBlockedAt[playerid] != WzHudBlockedSeen[playerid])
        {
            WzHudBlockedSeen[playerid] = WzHudBlockedAt[playerid];
            new now = GetTickCount();
            if (now - WzHudBlockedSent[playerid] > 300)
            {
                WzHudBlockedSent[playerid] = now;
                new notice[24];
                format(notice, sizeof notice, "%d|1500|%d", WzHudBlockedKind[playerid], WzHudBlockedMin[playerid]);
                CEF_EmitEvent(playerid, BROWSER_UI, "hud:blocked", CEF_STR(notice));
            }
        }

        new payload[192];
        format(payload, sizeof payload, "%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%s",
            floatround(hp), floatround(armour), GetPlayerMoney(playerid),
            weapon, ammo, hour, minute, speed, clip, GetPlayerScore(playerid), veh, air,
            CustomWeapons_HudIconCrc(playerid, weapon), (veh == 3) ? Bomb_HudRemaining(playerid, model) : -1,
            vhp, (vhp >= 0) ? WzHudVehMax[playerid] : 0, (vhp >= 0) ? WzHudVehName[playerid] : "");

        if (strcmp(payload, WzHudLast[playerid]) == 0)
            continue;
        strcopy(WzHudLast[playerid], payload, sizeof WzHudLast[]);
        CEF_EmitEvent(playerid, BROWSER_UI, "hud:state", CEF_STR(payload));
    }
    if (active == 0 && WzHudTimer != 0)
    {
        KillTimer(WzHudTimer);
        WzHudTimer = 0;
    }
    return 1;
}

// Height above the ground (the same ColAndreas lookup hunter.pwn uses to block the Hunter's
// weapons) and vertical speed of whoever is in an aircraft, from WzHud_Tick (a separate timer and
// an OnPlayerUpdate hook both crashed the server right after the CEF download). The webview keeps
// the tape moving with the last vertical speed, so a new value only goes out when the real one
// drifts from that prediction.
stock WzHud_AirUpdate(playerid, vehicleid)
{
    new Float:x, Float:y, Float:z, Float:groundZ;
    GetVehiclePos(vehicleid, x, y, z);
    CA_FindZ_For2DCoord(x, y, groundZ);
    new Float:agl = z - groundZ;
    if (agl < 0.0)
        agl = 0.0;

    new Float:vx, Float:vy, Float:vz;
    GetVehicleVelocity(vehicleid, vx, vy, vz);
    new Float:vs = vz * 50.0;

    new now = GetTickCount();
    if (WzHudAirAt[playerid] != 0)
    {
        new Float:predicted = WzHudAirAlt[playerid] + WzHudAirVs[playerid] * float(now - WzHudAirAt[playerid]) / 1000.0;
        if (floatabs(agl - predicted) < 0.25 && floatabs(vs - WzHudAirVs[playerid]) < 0.4)
            return 0;
    }
    WzHudAirAlt[playerid] = agl;
    WzHudAirVs[playerid] = vs;
    WzHudAirAt[playerid] = now;

    new data[24];
    format(data, sizeof data, "%d|%d", floatround(agl * 10.0), floatround(vs * 10.0));
    CEF_EmitEvent(playerid, BROWSER_UI, "hud:air", CEF_STR(data));
    return 1;
}

// After login, once the WZ chat is on (same conditions: UI browser live).
stock WzHud_OnLogin(playerid)
{
    return WzHud_Set(playerid, WZHUD_DEFAULT);
}

CMD:hud(playerid, params[])
{
    if (Player[playerid][AdminLevel] < 3)
        return SendWZMessage(playerid, COLOR_CRIMSON, "No tienes permisos para usar este comando.");

    new variant;
    if (sscanf(params, "i", variant) || variant < 0 || variant > 3)
        return SendWZMessage(playerid, COLOR_CRIMSON, "Uso: /hud [0-3]  (1 Barra, 2 Placa, 3 Cinta, 0 apagado)");

    if (!WzHud_Set(playerid, variant))
        return SendWZMessage(playerid, COLOR_CRIMSON, "El HUD nuevo necesita la interfaz CEF activa.");

    if (variant == 0)
        SendWZMessage(playerid, COLOR_GREEN, "HUD nuevo apagado.");
    else
        SendWZMessage(playerid, COLOR_GREEN, "HUD de prueba cambiado (solo hasta que te reconectes).");
    return 1;
}
