// Compile-time redirect of the chat natives to the WZ chat (systems/ui/chat_cef.pwn).
//
// Included before every module, so every later call to these natives goes
// through WzChat_* instead. The real natives stay reachable through the WzReal_*
// aliases. Plain #define + alias instead of pp-hooks "hook native": nothing is
// patched at run time, and the gamemode never used native hooks before.

native WzReal_SendClientMessage(playerid, color, const message[]) = SendClientMessage;
native WzReal_SendClientMessageToAll(color, const message[]) = SendClientMessageToAll;
native WzReal_CEF_ToggleChatInput(playerid, bool:toggle) = CEF_ToggleChatInput;
native WzReal_CEF_ClearChat(playerid) = CEF_ClearChat;

#define SendClientMessage WzChat_SendClientMessage
#define SendClientMessageToAll WzChat_SendClientMessageToAll
#define CEF_ToggleChatInput WzChat_ToggleChatInput
#define CEF_ClearChat WzChat_ClearChat
