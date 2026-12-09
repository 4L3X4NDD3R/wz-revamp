import { useSyncExternalStore } from "react";
import { cefEmit, cefOn } from "@shared/cef";

/** One run of text with a single colour (SA-MP {RRGGBB} codes split a line into runs). */
export interface ChatRun {
  text: string;
  color: string;
}

export interface ChatLine {
  id: number;
  at: number;
  /** Leading channel tag ("R", "G", "PM", "WZ", ...) pulled out of "[R] ..." lines. */
  tag: string | null;
  tagColor: string;
  runs: ChatRun[];
}

export interface ChatState {
  lines: ChatLine[];
  /** Server opened the input (T / F6). */
  open: boolean;
  enabled: boolean;
  /** F7, like SA-MP: 0 visible, 1 semi-transparent, 2 hidden (the open input always shows). */
  mode: 0 | 1 | 2;
}

const MAX_LINES = 120;
let nextId = 1;
let state: ChatState = { lines: [], open: false, enabled: false, mode: 0 };
const listeners = new Set<() => void>();

function set(next: Partial<ChatState>) {
  state = { ...state, ...next };
  listeners.forEach((l) => l());
}

/**
 * Lift colours that are too dark to read over the game (the [G] blue 0052EB,
 * dark clan colours): keep the hue, raise the lightness until the colour has
 * enough luminance. Light colours are left as they are.
 */
const MIN_LUMINANCE = 0.2;

function luminance(r: number, g: number, b: number) {
  const lin = (c: number) => {
    const v = c / 255;
    return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
  };
  return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b);
}

export function readable(hex: string): string {
  const n = Number.parseInt(hex.slice(1), 16);
  let r = (n >> 16) & 255;
  let g = (n >> 8) & 255;
  let b = n & 255;
  if (luminance(r, g, b) >= MIN_LUMINANCE) return hex;
  // Mix towards white in small steps until it is readable.
  for (let t = 0.05; t <= 1; t += 0.05) {
    const mr = Math.round(r + (255 - r) * t);
    const mg = Math.round(g + (255 - g) * t);
    const mb = Math.round(b + (255 - b) * t);
    if (luminance(mr, mg, mb) >= MIN_LUMINANCE) {
      r = mr;
      g = mg;
      b = mb;
      break;
    }
  }
  return `#${((r << 16) | (g << 8) | b).toString(16).padStart(6, "0")}`;
}

/** SA-MP colour as sent by SendClientMessage (0xRRGGBBAA, possibly negative). */
function rgbaToHex(color: number): string {
  const rgb = (color >>> 8) & 0xffffff;
  return `#${rgb.toString(16).padStart(6, "0")}`;
}

const TAG_RE = /^\[([A-Za-z0-9 \-]{1,10})\]\s*/;

/** Split "{RRGGBB}" colour codes into runs, starting with the line's base colour. */
export function parseLine(text: string, base: string): Omit<ChatLine, "id" | "at"> {
  let tag: string | null = null;
  let body = text;
  const m = TAG_RE.exec(body);
  if (m) {
    tag = m[1].toUpperCase();
    body = body.slice(m[0].length);
  }

  const runs: ChatRun[] = [];
  let color = base;
  const re = /\{([0-9a-fA-F]{6})\}/g;
  let last = 0;
  let match: RegExpExecArray | null;
  while ((match = re.exec(body))) {
    if (match.index > last) runs.push({ text: body.slice(last, match.index), color });
    color = readable(`#${match[1].toLowerCase()}`);
    last = re.lastIndex;
  }
  if (last < body.length) runs.push({ text: body.slice(last), color });
  return { tag, tagColor: base, runs };
}

export function pushChat(color: number | string, text: string) {
  const base = readable(typeof color === "string" ? color : rgbaToHex(color));
  const line: ChatLine = { id: nextId++, at: Date.now(), ...parseLine(text, base) };
  const lines = state.lines.length >= MAX_LINES ? state.lines.slice(-(MAX_LINES - 1)) : state.lines.slice();
  lines.push(line);
  set({ lines });
}

export function setChatOpen(open: boolean) {
  if (state.open !== open) set({ open });
}

export function setChatEnabled(enabled: boolean) {
  if (state.enabled !== enabled) set({ enabled, open: enabled ? state.open : false });
}

export function cycleChatMode() {
  set({ mode: ((state.mode + 1) % 3) as ChatState["mode"] });
}

export function clearChat() {
  set({ lines: [] });
}

export function useChat(): ChatState {
  return useSyncExternalStore(
    (l) => {
      listeners.add(l);
      return () => listeners.delete(l);
    },
    () => state
  );
}

let bound = false;
/** Messages can arrive while another view is mounted: keep them in the store. */
export function bindChatStore() {
  if (bound) return;
  bound = true;
  cefOn("chat:enable", (on: unknown) => setChatEnabled(on !== false && on !== 0));
  cefOn("chat:msg", (color: unknown, text: unknown) => pushChat(Number(color) || -1, String(text ?? "")));
  cefOn("chat:open", () => setChatOpen(true));
  cefOn("chat:close", () => setChatOpen(false));
  cefOn("chat:clear", () => clearChat());
  cefOn("chat:mode_cycle", () => cycleChatMode());
  // Liveness check from the server (every 15 s): answer with whether the input is open,
  // so it can notice a dead link or a "chat open" flag that got out of sync.
  cefOn("chat:ping", () => cefEmit("chat:pong", state.open ? "1" : "0"));
}
