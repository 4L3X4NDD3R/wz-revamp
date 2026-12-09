// SA-MP client commands (/headmove, /fpslimit, /dl, /save, /rcon, ...) typed in
// the WZ chat. The WZ chat replaces SA-MP's input, so those commands would never
// reach SA-MP: a "/command" that is not a server command goes to warzone.asi
// (WZ-UI command 7), which runs it from SA-MP's own command table and answers
// with RPC 227 (launcher/warzone-client/src/client_cmd.rs). No answer in
// WZCMD_REPLY_TIMEOUT_MS (old warzone.asi) = treated as "does not exist".

#include <pp-hooks>
#include <Pawn.RakNet>

#define WZCMD_UI_RPC            (224)
#define WZCMD_UI_VERSION        (1)
#define WZCMD_UI_CMD            (7)
#define WZCMD_REPLY_VERSION     (1)
#define WZCMD_REPLY_TIMEOUT_MS  (1500)
#define WZCMD_RESULT_RAN        (1)

// warzone.asi -> server: u8 version (1), u8 result (0 not found, 1 ran,
// 2 table unavailable), u8 length, command name.
const WZ_CLIENT_CMD_RPC = 227;

new WzCmdPendingGen[MAX_PLAYERS];
new WzCmdPendingName[MAX_PLAYERS][33];
new WzCmdReplyName[MAX_PLAYERS][33];

// line = command without the leading '/', e.g. "fpslimit 60".
stock WzChat_RunClientCommand(playerid, const line[])
{
    new len = strlen(line);
    if (len > 127)
        len = 127;

    new k = 0;
    while (k < len && k < sizeof WzCmdPendingName[] - 1 && line[k] != ' ')
    {
        WzCmdPendingName[playerid][k] = line[k];
        k++;
    }
    WzCmdPendingName[playerid][k] = '\0';

    new BitStream:bs = BS_New();
    BS_WriteValue(bs,
        PR_UINT8, WZCMD_UI_VERSION,
        PR_UINT8, WZCMD_UI_CMD,
        PR_UINT8, len
    );
    for (new i = 0; i < len; i++)
        BS_WriteValue(bs, PR_UINT8, line[i] & 0xFF);
    PR_SendRPC(bs, playerid, WZCMD_UI_RPC);
    BS_Delete(bs);

    new gen = ++WzCmdPendingGen[playerid];
    SetTimerEx("WzCmd_ReplyTimeout", WZCMD_REPLY_TIMEOUT_MS, false, "ii", playerid, gen);
    return 1;
}

forward WzCmd_ReplyTimeout(playerid, gen);
public WzCmd_ReplyTimeout(playerid, gen)
{
    if (!IsPlayerConnected(playerid) || gen != WzCmdPendingGen[playerid] || WzCmdPendingName[playerid][0] == '\0')
        return 0;
    WzChat_UnknownCommand(playerid, WzCmdPendingName[playerid]);
    WzCmdPendingName[playerid][0] = '\0';
    return 1;
}

// Never call stocks inside a Pawn.RakNet handler (corrupts the AMX stack, see
// launcher_auth.pwn): only natives and array writes here.
ICustomRPC:WZ_CLIENT_CMD_RPC(playerid, BitStream:bs)
{
    new version = 0, result = 0, len = 0;
    BS_ReadUint8(bs, version);
    BS_ReadUint8(bs, result);
    BS_ReadUint8(bs, len);
    if (version != WZCMD_REPLY_VERSION)
        return 1;
    if (len > 32)
        len = 32;
    for (new i = 0; i < len; i++)
    {
        new c = 0;
        BS_ReadUint8(bs, c);
        WzCmdReplyName[playerid][i] = (c < 0x20 || c > 0x7E) ? '?' : c;
    }
    WzCmdReplyName[playerid][len] = '\0';
    SetTimerEx("WzCmd_ReplyDeferred", 0, false, "ii", playerid, result);
    return 1;
}

forward WzCmd_ReplyDeferred(playerid, result);
public WzCmd_ReplyDeferred(playerid, result)
{
    if (!IsPlayerConnected(playerid))
        return 0;
    // Answered: the timeout must not print anything.
    WzCmdPendingGen[playerid]++;
    WzCmdPendingName[playerid][0] = '\0';
    if (result != WZCMD_RESULT_RAN)
        WzChat_UnknownCommand(playerid, WzCmdReplyName[playerid]);
    return 1;
}

// --- SA-MP's own chat lines --------------------------------------------------
// With the WZ chat on, warzone.asi keeps the lines SA-MP prints by itself
// (screenshot taken, /fpslimit answers...) out of SA-MP's chat and sends them
// here (RPC 228: u8 version, u32 text ARGB, u32 prefix ARGB, u8 len + prefix,
// u8 len + text; chat_forward.rs). Turned on with WZ-UI command 8.

#define WZFWD_UI_CMD        (8)
#define WZFWD_VERSION       (1)
#define WZFWD_SLOTS         (32)
const WZ_CHAT_LINE_RPC = 228;

new WzFwdPlayer[WZFWD_SLOTS];
new WzFwdTextColor[WZFWD_SLOTS];
new WzFwdPrefixColor[WZFWD_SLOTS];
new WzFwdPrefix[WZFWD_SLOTS][28];
new WzFwdText[WZFWD_SLOTS][144];
new WzFwdNext;

stock WzChat_SetNativeForward(playerid, bool:on)
{
    new BitStream:bs = BS_New();
    BS_WriteValue(bs,
        PR_UINT8, WZCMD_UI_VERSION,
        PR_UINT8, WZFWD_UI_CMD,
        PR_UINT8, on ? 1 : 0
    );
    PR_SendRPC(bs, playerid, WZCMD_UI_RPC);
    BS_Delete(bs);
    return 1;
}

// Natives and array writes only (Pawn.RakNet handler).
ICustomRPC:WZ_CHAT_LINE_RPC(playerid, BitStream:bs)
{
    new version = 0, b0 = 0, b1 = 0, b2 = 0, b3 = 0, len = 0, c = 0;
    BS_ReadUint8(bs, version);
    if (version != WZFWD_VERSION)
        return 1;

    new slot = WzFwdNext;
    WzFwdNext = (WzFwdNext + 1) % WZFWD_SLOTS;
    WzFwdPlayer[slot] = playerid;

    BS_ReadUint8(bs, b0); BS_ReadUint8(bs, b1); BS_ReadUint8(bs, b2); BS_ReadUint8(bs, b3);
    WzFwdTextColor[slot] = b0 | (b1 << 8) | (b2 << 16) | (b3 << 24);
    BS_ReadUint8(bs, b0); BS_ReadUint8(bs, b1); BS_ReadUint8(bs, b2); BS_ReadUint8(bs, b3);
    WzFwdPrefixColor[slot] = b0 | (b1 << 8) | (b2 << 16) | (b3 << 24);

    BS_ReadUint8(bs, len);
    if (len > 27)
        len = 27;
    for (new i = 0; i < len; i++)
    {
        BS_ReadUint8(bs, c);
        WzFwdPrefix[slot][i] = (c < 0x20) ? ' ' : c;
    }
    WzFwdPrefix[slot][len] = '\0';

    BS_ReadUint8(bs, len);
    if (len > 143)
        len = 143;
    for (new i = 0; i < len; i++)
    {
        BS_ReadUint8(bs, c);
        WzFwdText[slot][i] = (c < 0x20) ? ' ' : c;
    }
    WzFwdText[slot][len] = '\0';

    SetTimerEx("WzFwd_Deferred", 0, false, "ii", slot, playerid);
    return 1;
}

forward WzFwd_Deferred(slot, playerid);
public WzFwd_Deferred(slot, playerid)
{
    if (WzFwdPlayer[slot] != playerid || !IsPlayerConnected(playerid))
        return 0;
    // Straight to the browser: going through SendClientMessage would bounce back
    // through SA-MP's chat (and the asi) if the WZ chat were off.
    if (!WzChat_IsOn(playerid))
        return 0;

    // SA-MP colours are ARGB; the WZ chat takes RGBA like SendClientMessage.
    new rgba = (WzFwdTextColor[slot] << 8) | 0xFF;
    new line[200];
    if (WzFwdPrefix[slot][0] != '\0')
        format(line, sizeof line, "{%06x}%s {%06x}%s",
            WzFwdPrefixColor[slot] & 0xFFFFFF, WzFwdPrefix[slot],
            WzFwdTextColor[slot] & 0xFFFFFF, WzFwdText[slot]);
    else
        format(line, sizeof line, "%s", WzFwdText[slot]);
    CEF_EmitEvent(playerid, BROWSER_UI, "chat:msg", CEF_INT(rgba), CEF_STR(line));
    return 1;
}

hook OnPlayerConnect(playerid)
{
    WzCmdPendingGen[playerid]++;
    WzCmdPendingName[playerid][0] = '\0';
    return 1;
}
