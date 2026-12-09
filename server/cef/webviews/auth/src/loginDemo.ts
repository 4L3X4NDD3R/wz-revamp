// Dev-only: simulates the server side of the login terminal in a normal browser.
//   npm run dev --prefix server/cef/webviews/ui  ->  /?demo=login, register, blocked or pending
// Passwords starting with "error" answer with a wrong-password error; anything else logs in.
import type { CefCallback } from "@shared/cef";

export function startLoginDemo(mode: "login" | "register" | "blocked" | "pending") {
  if (window.cef) return;

  const listeners = new Map<string, Set<CefCallback>>();
  const fire = (event: string, ...args: unknown[]) =>
    listeners.get(event)?.forEach((cb) => cb(...args));
  const later = (ms: number, fn: () => void) => window.setTimeout(fn, ms);

  // "pending" starts verifying and gets the ok 2.5s later, like a slow handshake.
  let init =
    mode === "blocked"
      ? "login|Omar_Warzone|23|50|Operacion Desierto|0"
      : mode === "pending"
        ? "login|Omar_Warzone|23|50|Operacion Desierto|2"
        : `${mode}|Omar_Warzone|23|50|Operacion Desierto|1`;
  if (mode === "pending") {
    window.setTimeout(() => {
      init = "login|Omar_Warzone|23|50|Operacion Desierto|1";
      fire("auth:init", init);
    }, 2500);
  }
  let attempts = 3;

  window.cef = {
    on(event, cb) {
      if (!listeners.has(event)) listeners.set(event, new Set());
      listeners.get(event)!.add(cb);
    },
    off(event, cb) {
      listeners.get(event)?.delete(cb);
    },
    emit(event, ...args) {
      console.info("[login demo] emit", event, args);
      if (event === "ui:ready") later(150, () => fire("auth:init", init));
      if (event === "auth:ready") later(80, () => fire("auth:init", init));
      if (event === "auth:submit") {
        const pass = String(args[0] ?? "");
        later(700, () => {
          if (pass.startsWith("error")) {
            attempts -= 1;
            fire("auth:error", `Contrasena incorrecta.|${attempts}`);
          } else {
            fire("auth:close");
          }
        });
      }
      if (event === "auth:cancel") console.info("[login demo] player would be kicked");
    },
  };

  // The shell emits ui:ready once the bridge exists; make sure init arrives either way.
  later(400, () => fire("auth:init", init));
}
