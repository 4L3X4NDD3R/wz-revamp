export type CefCallback = (...args: unknown[]) => void;

declare global {
  interface Window {
    cef?: {
      emit: (event: string, ...args: unknown[]) => void;
      on: (event: string, callback: CefCallback) => void;
      off: (event: string, callback: CefCallback) => void;
    };
  }
}

type PendingSub = { event: string; callback: CefCallback };

const pendingOns: PendingSub[] = [];
let bridgePoll: number | null = null;

function flushPendingOns() {
  if (!cefReady()) return;
  for (const sub of pendingOns) {
    window.cef!.on(sub.event, sub.callback);
  }
  pendingOns.length = 0;
  if (bridgePoll !== null) {
    window.clearInterval(bridgePoll);
    bridgePoll = null;
  }
}

function ensureBridgePoll() {
  if (bridgePoll !== null || typeof window === "undefined") return;
  bridgePoll = window.setInterval(() => {
    if (cefReady()) flushPendingOns();
  }, 50);
}

export function cefReady(): boolean {
  return typeof window !== "undefined" && "cef" in window && !!window.cef;
}

export function cefEmit(event: string, ...args: unknown[]) {
  if (!cefReady()) return;
  window.cef!.emit(event, ...args);
}

export function cefOn(event: string, callback: CefCallback) {
  if (cefReady()) {
    window.cef!.on(event, callback);
    return;
  }
  pendingOns.push({ event, callback });
  ensureBridgePoll();
}

export function cefOff(event: string, callback: CefCallback) {
  for (let i = pendingOns.length - 1; i >= 0; i--) {
    if (pendingOns[i].event === event && pendingOns[i].callback === callback) {
      pendingOns.splice(i, 1);
    }
  }
  if (!cefReady()) return;
  window.cef!.off(event, callback);
}
