// WZ chat: the chat drawn by the CEF UI (cef/webviews/chat) instead of SA-MP's.
//
// Who gets it: logged-in players whose UI browser is live and whose shell said
// ui:ready. Everyone else keeps SA-MP's chat exactly as before.
//
// How:
// - Messages: SendClientMessage / SendClientMessageToAll are redirected at
//   compile time (modules/cef/cef_chat_redirect.pwn). For a player with the WZ chat the line goes to the browser
//   ("chat:msg" color, text) and NOT to SA-MP's chat, which stays empty
//   (CEF_ClearChat when the WZ chat turns on). SA-MP's chat window stays on, so
//   anything the client prints by itself ("Server closed the connection") is
//   still visible.
// - Input: SA-MP's input stays disabled (CEF_ToggleChatInput is redirected: features
//   still call it, but it only records whether typing is allowed right now).
//   T / F6 arrive through omp-cef key capture (OnCefPressKey); the server focuses
//   the browser and sends "chat:open". The browser sends back "chat:send" (text)
//   and "chat:close". Commands go through Pawn.CMD (PC_EmulateCommand), the rest
//   through WzChat_ProcessText, the same function OnPlayerText uses.
// - The UI browser stays visible (transparent) while the WZ chat is on, so
//   Cef_HideNow (cef_core) skips the real hide for these players.

#include <pp-hooks>

#define WZCHAT_VK_T         (0x54)
#define WZCHAT_VK_F6        (0x75)
// F7 cycles the chat like SA-MP's: visible, semi-transparent, hidden.
#define WZCHAT_VK_F7        (0x76)
#define WZCHAT_MAX_INPUT    (128)
#define WZCHAT_SEND_GAP_MS  (400)
#define WZCHAT_CMD_DELAY_MS (150)

new bool:WzChatOn[MAX_PLAYERS];
new bool:WzChatOpen[MAX_PLAYERS];
// Last value features asked for through CEF_ToggleChatInput (false while a
// focused panel is up).
new bool:WzChatInputAllowed[MAX_PLAYERS];
new       WzChatLastSend[MAX_PLAYERS];

// Liveness check. After several minutes AFK the chat stopped answering (T dead, no new
// lines) while the game was fine: the server pings the chat page every
// WZCHAT_PING_MS and the page answers "chat:pong" with its input state. Without an
// answer for WZCHAT_SILENT_MS the server logs it and re-sends everything the chat
// needs (key capture, enable); a pong that disagrees twice with the server's "input
// open" flag resets that flag. The traffic also keeps the CEF link from idling.
#define WZCHAT_PING_MS      (15000)
#define WZCHAT_SILENT_MS    (45000)
new       WzChatLastPong[MAX_PLAYERS];
new bool:WzChatSilent[MAX_PLAYERS];
new       WzChatMismatch[MAX_PLAYERS];

forward OnCefChatSend(playerid, browserid, const text[]);
forward OnCefChatClose(playerid, browserid);
forward OnCefChatPong(playerid, browserid, const pageState[]);
forward WzChat_Watchdog();

hook OnGameModeInit()
{
    CEF_RegisterEvent("chat:send", "OnCefChatSend", Argument_String);
    CEF_RegisterEvent("chat:close", "OnCefChatClose");
    CEF_RegisterEvent("chat:pong", "OnCefChatPong", Argument_String);
    SetTimer("WzChat_Watchdog", WZCHAT_PING_MS, true);
    return 1;
}

hook OnPlayerConnect(playerid)
{
    WzChatOn[playerid] = false;
    WzChatOpen[playerid] = false;
    WzChatInputAllowed[playerid] = true;
    WzChatLastSend[playerid] = 0;
    WzChatLastPong[playerid] = 0;
    WzChatSilent[playerid] = false;
    WzChatMismatch[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    #pragma unused reason
    WzChatOn[playerid] = false;
    WzChatOpen[playerid] = false;
    return 1;
}

// Called from cef_core (Cef_HideNow), defined later: no tag, no forward.
stock WzChat_IsOn(playerid)
{
    if (playerid < 0 || playerid >= MAX_PLAYERS)
        return 0;
    return WzChatOn[playerid] ? 1 : 0;
}

// Turn the WZ chat on after login. Returns 0 (SA-MP chat stays) when the UI is
// not usable for this player.
stock WzChat_Enable(playerid)
{
    if (WzChatOn[playerid])
        return 1;
    if (!Cef_IsPlayerReady(playerid) || !Cef_IsBrowserLive(playerid) || !Cef_IsUiReady(playerid))
        return 0;

    // Login-time lines would otherwise reappear in SA-MP's (now unused) chat.
    CEF_ClearChat(playerid);

    WzChatOn[playerid] = true;
    WzChatOpen[playerid] = false;
    WzChatLastPong[playerid] = GetTickCount();
    WzChatSilent[playerid] = false;
    WzChatMismatch[playerid] = 0;
    CEF_ToggleChatInput(playerid, WzChatInputAllowed[playerid]);
    CEF_SetKeyCapture(playerid, true);
    CEF_EnableKey(playerid, WZCHAT_VK_T, true);
    CEF_EnableKey(playerid, WZCHAT_VK_F6, true);
    CEF_EnableKey(playerid, WZCHAT_VK_F7, true);

    CEF_EmitEvent(playerid, BROWSER_UI, "chat:enable", CEF_BOOL(true));
    CEF_SetBrowserVisible(playerid, BROWSER_UI, true);
    // SA-MP's own lines (screenshots, client commands) go to the WZ chat too.
    WzChat_SetNativeForward(playerid, true);
    printf("[chat] wz chat on for player %d", playerid);
    return 1;
}

// After a browser reload the shell lost its state.
stock WzChat_OnUiReady(playerid)
{
    if (!WzChatOn[playerid])
        return 0;
    WzChatOpen[playerid] = false;
    CEF_EmitEvent(playerid, BROWSER_UI, "chat:enable", CEF_BOOL(true));
    CEF_SetBrowserVisible(playerid, BROWSER_UI, true);
    return 1;
}

static WzChat_CloseInput(playerid, bool:tell_browser)
{
    if (!WzChatOpen[playerid])
        return 0;
    WzChatOpen[playerid] = false;
    CEF_SetEscapeMenuMode(playerid, CEF_ESCAPE_MENU_GTA);
    // Only unfocus when no focused panel took over meanwhile.
    if (WzChatInputAllowed[playerid])
        CEF_FocusBrowser(playerid, BROWSER_UI, false);
    if (tell_browser)
        CEF_EmitEvent(playerid, BROWSER_UI, "chat:close");
    return 1;
}

static WzChat_OpenInput(playerid)
{
    if (!WzChatOn[playerid] || WzChatOpen[playerid] || !WzChatInputAllowed[playerid])
        return 0;
    if (!Player[playerid][Logged])
        return 0;

    WzChatOpen[playerid] = true;
    // Escape goes to the page (cef:escape_menu) instead of opening GTA's menu.
    CEF_SetEscapeMenuMode(playerid, CEF_ESCAPE_MENU_CUSTOM);
    CEF_SetBrowserVisible(playerid, BROWSER_UI, true);
    CEF_FocusBrowser(playerid, BROWSER_UI, true);
    CEF_EmitEvent(playerid, BROWSER_UI, "chat:open");
    return 1;
}

public OnCefPressKey(playerid, key, scancode, modifiers, bool:down, bool:repeat)
{
    #pragma unused scancode, modifiers
    if (!down || repeat)
        return 1;
    if (key == WZCHAT_VK_T || key == WZCHAT_VK_F6)
        WzChat_OpenInput(playerid);
    else if (key == WZCHAT_VK_F7 && WzChatOn[playerid])
        CEF_EmitEvent(playerid, BROWSER_UI, "chat:mode_cycle");
    return 1;
}

public OnCefChatClose(playerid, browserid)
{
    #pragma unused browserid
    WzChat_CloseInput(playerid, false);
    return 1;
}

// Everything the chat needs from the server side, as at login.
static WzChat_Restore(playerid)
{
    WzChatOpen[playerid] = false;
    CEF_SetEscapeMenuMode(playerid, CEF_ESCAPE_MENU_GTA);
    CEF_SetKeyCapture(playerid, true);
    CEF_EnableKey(playerid, WZCHAT_VK_T, true);
    CEF_EnableKey(playerid, WZCHAT_VK_F6, true);
    CEF_EnableKey(playerid, WZCHAT_VK_F7, true);
    CEF_EmitEvent(playerid, BROWSER_UI, "chat:enable", CEF_BOOL(true));
    CEF_SetBrowserVisible(playerid, BROWSER_UI, true);
    return 1;
}

public OnCefChatPong(playerid, browserid, const pageState[])
{
    #pragma unused browserid
    if (playerid < 0 || playerid >= MAX_PLAYERS || !WzChatOn[playerid])
        return 1;
    new now = GetTickCount();
    if (WzChatSilent[playerid])
    {
        printf("[chat] player %d: the chat answers again after %d s", playerid, (now - WzChatLastPong[playerid]) / 1000);
        WzChatSilent[playerid] = false;
    }
    WzChatLastPong[playerid] = now;

    // The page says whether its input is open; the server keeps its own flag. A
    // difference that lasts two checks (15 s apart) is a stuck flag: T would be
    // ignored forever if the server believes the input is open.
    new bool:pageOpen = (pageState[0] == '1');
    if (pageOpen == WzChatOpen[playerid])
    {
        WzChatMismatch[playerid] = 0;
        return 1;
    }
    if (++WzChatMismatch[playerid] < 2)
        return 1;
    WzChatMismatch[playerid] = 0;
    printf("[chat] player %d: input flag out of sync (page %d, server %d), resetting", playerid, pageOpen, WzChatOpen[playerid]);
    if (pageOpen)
        CEF_EmitEvent(playerid, BROWSER_UI, "chat:close");
    WzChat_Restore(playerid);
    return 1;
}

public WzChat_Watchdog()
{
    new now = GetTickCount();
    for (new playerid = 0; playerid < MAX_PLAYERS; playerid++)
    {
        if (!IsPlayerConnected(playerid) || !WzChatOn[playerid])
            continue;
        if (now - WzChatLastPong[playerid] > WZCHAT_SILENT_MS)
        {
            if (!WzChatSilent[playerid])
            {
                WzChatSilent[playerid] = true;
                printf("[chat] player %d: the chat has not answered for %d s, restoring it", playerid, (now - WzChatLastPong[playerid]) / 1000);
            }
            WzChat_Restore(playerid);
        }
        CEF_EmitEvent(playerid, BROWSER_UI, "chat:ping");
    }
    return 1;
}

// The client sends UTF-8. omp-cef converts it to the server's ANSI code page on
// Windows but passes it through on Linux; turn the Latin-1 range back into
// cp1252 bytes so names and accents match the rest of the chat.
static WzChat_FromUtf8(dest[], const src[], size)
{
    new j = 0, i = 0, c;
    while ((c = src[i]) != '\0' && j < size - 1)
    {
        if ((c == 0xC2 || c == 0xC3) && (0x80 <= src[i + 1] <= 0xBF))
        {
            dest[j++] = (c == 0xC2) ? src[i + 1] : (src[i + 1] + 0x40);
            i += 2;
            continue;
        }
        // Anything else outside ASCII that is still multi-byte UTF-8: drop it.
        if (c >= 0xC4 && c <= 0xF4)
        {
            i++;
            while (0x80 <= src[i] <= 0xBF)
                i++;
            continue;
        }
        // Control characters would break SA-MP's chat for other players.
        dest[j++] = (c < 0x20) ? ' ' : c;
        i++;
    }
    dest[j] = '\0';
    return j;
}

public OnCefChatSend(playerid, browserid, const text[])
{
    #pragma unused browserid
    WzChat_CloseInput(playerid, false);

    if (!WzChatOn[playerid] || !Player[playerid][Logged])
        return 1;

    new now = GetTickCount();
    if (WzChatLastSend[playerid] != 0 && now - WzChatLastSend[playerid] < WZCHAT_SEND_GAP_MS)
        return 1;
    WzChatLastSend[playerid] = now;

    new msg[WZCHAT_MAX_INPUT + 1];
    WzChat_FromUtf8(msg, text, sizeof msg);

    // Trim leading spaces like SA-MP's input.
    new start = 0;
    while (msg[start] == ' ')
        start++;
    if (msg[start] == '\0')
        return 1;
    if (start > 0)
        strdel(msg, 0, start);

    if (msg[0] == '/')
    {
        if (msg[1] == '\0' || msg[1] == ' ')
            return 1;

        new cmd[32], k = 0;
        while (msg[k + 1] != '\0' && msg[k + 1] != ' ' && k < sizeof cmd - 1)
        {
            cmd[k] = tolower(msg[k + 1]);
            k++;
        }
        cmd[k] = '\0';

        if (!PC_CommandExists(cmd))
        {
            // Maybe a SA-MP client command (/headmove, /fpslimit...): warzone.asi
            // runs it or answers that it does not exist (chat_client_cmd.pwn).
            WzChat_RunClientCommand(playerid, msg[1]);
            return 1;
        }
        WzChat_RunServerCommand(playerid, cmd, msg[k + 1]);
        return 1;
    }

    WzChat_ProcessText(playerid, msg);
    return 1;
}

// Runs a server command typed in the WZ chat from a timer, calling the
// command's public itself. Running it here (PC_EmulateCommand inside the omp-cef
// event) crashed the server as soon as the command waited on something
// (AwaitDialog in /c): PawnPlus cannot pause a script that sits inside a native
// call. A timer starts it with nothing below it, like SA-MP's own chat does.
stock WzChat_RunServerCommand(playerid, const cmd[], const params[])
{
    new fn[40], want[40];
    format(want, sizeof want, "pc_cmd_%s", cmd);

    // Public names keep the case of the source (CMD:darVIP): look them up
    // without case, the way Pawn.CMD matches commands.
    fn[0] = '\0';
    for (new i = 0, n = amx_num_publics(); i < n; i++)
    {
        new name[40];
        amx_public_name(i, name);
        if (!strcmp(name, want, true))
        {
            fn = name;
            break;
        }
    }
    if (fn[0] == '\0')
    {
        WzChat_UnknownCommand(playerid, cmd);
        return 0;
    }

    new p = 0;
    while (params[p] == ' ')
        p++;
    // Empty params as "\1" (what isnull() expects from Pawn.CMD).
    // A short delay too, so no key from the chat reaches a dialog the command opens.
    if (params[p] == '\0')
        SetTimerEx(fn, WZCHAT_CMD_DELAY_MS, false, "is", playerid, "\1");
    else
        SetTimerEx(fn, WZCHAT_CMD_DELAY_MS, false, "is", playerid, params[p]);
    return 1;
}

// Replaces SA-MP's "SERVER: Unknown command." for both chats.
stock WzChat_UnknownCommand(playerid, const cmd[])
{
    new line[144];
    format(line, sizeof line, "[WZ] {E6DFC8}El comando {D6A34A}/%s{E6DFC8} no existe. Usa {D6A34A}/comandos{E6DFC8} para ver la lista.", cmd);
    SendClientMessage(playerid, 0x8FAE5FFF, line);
    return 1;
}

// Pawn.CMD: result -1 = no such command (typed in SA-MP's own chat).
forward OnPlayerCommandPerformed(playerid, cmd[], params[], result, flags);
public OnPlayerCommandPerformed(playerid, cmd[], params[], result, flags)
{
    #pragma unused params, flags
    if (result == -1)
    {
        WzChat_UnknownCommand(playerid, cmd);
        return 1;
    }
    return result;
}

// All player text, from SA-MP's chat (OnPlayerText) or the WZ chat (chat:send).
// Calling OnPlayerText ourselves from an omp-cef event (CallLocalFunction or
// pawn_call_public) raised "bad entry point" and wrecked the AMX stack, so the
// old "hook OnPlayerText" handlers are plain stocks dispatched from here.
stock WzChat_ProcessText(playerid, text[])
{
    Playtime_OnText(playerid, text);
    if (!AdminChat_OnText(playerid, text))   // "!" admin chat
        return 0;
    if (!Company_OnText(playerid, text))     // "$" company chat
        return 0;
    Comms_OnText(playerid, text);            // local / clan chat
    return 0;
}

hook OnPlayerText(playerid, text[])
{
    WzChat_ProcessText(playerid, text);
    return 0;
}

// --- native redirects (see modules/cef/cef_chat_redirect.pwn) ---------------

stock WzChat_SendClientMessage(playerid, color, const message[])
{
    if (0 <= playerid < MAX_PLAYERS && WzChatOn[playerid])
    {
        CEF_EmitEvent(playerid, BROWSER_UI, "chat:msg", CEF_INT(color), CEF_STR(message));
        return 1;
    }
    return WzReal_SendClientMessage(playerid, color, message);
}

stock WzChat_SendClientMessageToAll(color, const message[])
{
    foreach (new i : Player)
    {
        if (WzChatOn[i])
            CEF_EmitEvent(i, BROWSER_UI, "chat:msg", CEF_INT(color), CEF_STR(message));
        else
            WzReal_SendClientMessage(i, color, message);
    }
    return 1;
}

stock WzChat_ToggleChatInput(playerid, bool:toggle)
{
    if (0 <= playerid < MAX_PLAYERS)
    {
        WzChatInputAllowed[playerid] = toggle;
        if (WzChatOn[playerid])
        {
            // A focused panel opened over the chat: drop the input.
            if (!toggle && WzChatOpen[playerid])
            {
                WzChatOpen[playerid] = false;
                CEF_SetEscapeMenuMode(playerid, CEF_ESCAPE_MENU_GTA);
                CEF_EmitEvent(playerid, BROWSER_UI, "chat:close");
            }
            // SA-MP's own input never opens while the WZ chat is on.
            return WzReal_CEF_ToggleChatInput(playerid, false);
        }
    }
    return WzReal_CEF_ToggleChatInput(playerid, toggle);
}

stock WzChat_ClearChat(playerid)
{
    if (0 <= playerid < MAX_PLAYERS && WzChatOn[playerid])
        CEF_EmitEvent(playerid, BROWSER_UI, "chat:clear");
    return WzReal_CEF_ClearChat(playerid);
}
