// Former agent debug logger for the CEF lifecycle audit (session 428eba).
// It used a 768-cell stack buffer and opened/appended a file on every call, from
// deep call chains (CEF events, auth, class/backpack UI). That pushed the AMX stack
// to its limit and was the common point before the "Stack underflow" floods.
// Kept as a no-op so the existing call sites still compile; remove them over time.

#if defined _INC_cef_debug
    #endinput
#endif
#define _INC_cef_debug

stock AgentDbg_Log(const hypothesisId[], const location[], const message[], const dataJson[])
{
    #pragma unused hypothesisId, location, message, dataJson
}
