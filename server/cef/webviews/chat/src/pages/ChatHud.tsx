// In-game chat (passive HUD on the shared UI browser). Replaces the look of SA-MP's
// chat for players with CEF: messages come from the server ("chat:msg"), the input
// opens when the server says so ("chat:open", after T / F6) and every line typed
// goes back as "chat:send"; commands are run by the server.
import { useEffect, useLayoutEffect, useRef, useState, type KeyboardEvent } from "react";
import { useCef } from "@shared/CefProvider";
import { pushChat, setChatOpen, useChat, type ChatLine } from "../chatStore";

const MAX_INPUT = 128;
const HISTORY_KEY = "wz.chat.history";
const HISTORY_MAX = 30;

// Full black outline on every side, like SA-MP's own chat text (no glow or backdrop).
// Thick outline that grows with the font (about 2px at 24px), in 16 directions
// so it reads as a solid border like SA-MP's own text. No backdrop.
const SHADOW = (() => {
  const r = 0.085; // em
  const parts: string[] = [];
  for (let i = 0; i < 16; i++) {
    const a = (i / 16) * Math.PI * 2;
    parts.push(`${(Math.cos(a) * r).toFixed(3)}em ${(Math.sin(a) * r).toFixed(3)}em 0 #000`);
  }
  parts.push("0 0.06em 0.12em rgba(0,0,0,0.9)");
  return parts.join(", ");
})();
const LINE_HEIGHT = 1.34;

// Player settings, like SA-MP's /fontsize, /pagesize and /timestamp (kept per PC).
interface ChatSettings {
  fontSize: number; // -3..5, 0 = default
  pageSize: number; // 10..20 lines on screen
  timestamp: boolean;
}
const SETTINGS_KEY = "wz.chat.settings";
const DEFAULT_SETTINGS: ChatSettings = { fontSize: 0, pageSize: 10, timestamp: false };

function loadSettings(): ChatSettings {
  try {
    const raw = window.localStorage.getItem(SETTINGS_KEY);
    const v = raw ? (JSON.parse(raw) as Partial<ChatSettings>) : {};
    return {
      fontSize: Number.isInteger(v.fontSize) ? Math.min(5, Math.max(-3, v.fontSize as number)) : 0,
      pageSize: Number.isInteger(v.pageSize) ? Math.min(20, Math.max(10, v.pageSize as number)) : 10,
      timestamp: v.timestamp === true,
    };
  } catch {
    return { ...DEFAULT_SETTINGS };
  }
}

function saveSettings(v: ChatSettings) {
  try {
    window.localStorage.setItem(SETTINGS_KEY, JSON.stringify(v));
  } catch {
    /* storage may be unavailable inside the game */
  }
}

/** Base size follows the screen height (about 19px at 1125p); each /fontsize step is 10%. */
function fontSizeCss(step: number) {
  return `calc(clamp(12px, 1.7vh, 30px) * ${(1 + step * 0.1).toFixed(2)})`;
}

const WZ_GREEN = 0x8fae5fff;
function info(text: string) {
  pushChat(WZ_GREEN, `[WZ] {E6DFC8}${text}`);
}

function clock(at: number) {
  const d = new Date(at);
  return [d.getHours(), d.getMinutes(), d.getSeconds()].map((n) => String(n).padStart(2, "0")).join(":");
}

function loadHistory(): string[] {
  try {
    const raw = window.localStorage.getItem(HISTORY_KEY);
    const list = raw ? (JSON.parse(raw) as unknown) : [];
    return Array.isArray(list) ? list.filter((x): x is string => typeof x === "string").slice(-HISTORY_MAX) : [];
  } catch {
    return [];
  }
}

function saveHistory(list: string[]) {
  try {
    window.localStorage.setItem(HISTORY_KEY, JSON.stringify(list.slice(-HISTORY_MAX)));
  } catch {
    /* storage may be unavailable inside the game */
  }
}

function Line({ line, timestamp }: { line: ChatLine; timestamp: boolean }) {
  return (
    <div className="flex items-baseline gap-[0.45em]" style={{ lineHeight: LINE_HEIGHT }}>
      {timestamp ? (
        <span className="shrink-0 tabular-nums text-wz-text-muted" style={{ fontSize: "0.8em", textShadow: SHADOW }}>
          {clock(line.at)}
        </span>
      ) : null}
      {line.tag ? (
        <span
          className="relative shrink-0 bg-[rgba(15,18,13,0.7)] font-wz-display tracking-[0.06em]"
          style={{ color: line.tagColor, fontSize: "0.86em", lineHeight: 1.15, padding: "0 0.3em", top: "-0.06em" }}
        >
          {line.tag}
        </span>
      ) : null}
      <span className="min-w-0 break-words font-semibold" style={{ textShadow: SHADOW }}>
        {line.runs.map((run, i) => (
          <span key={i} style={{ color: run.color }}>
            {run.text}
          </span>
        ))}
      </span>
    </div>
  );
}

export default function ChatHud() {
  const { emit, on, off } = useCef();
  const { lines, open, mode } = useChat();
  const [text, setText] = useState("");
  const inputRef = useRef<HTMLInputElement>(null);
  const listRef = useRef<HTMLDivElement>(null);
  const history = useRef<string[]>(loadHistory());
  const historyPos = useRef(-1);
  const draft = useRef("");
  const [settings, setSettings] = useState<ChatSettings>(loadSettings);

  const updateSettings = (next: ChatSettings) => {
    setSettings(next);
    saveSettings(next);
  };

  /** Commands handled here instead of the server. true = handled. The other SA-MP
   *  client commands (/headmove, /fpslimit...) go to the server, which hands them
   *  to warzone.asi (chat_client_cmd.pwn). */
  const runLocal = (msg: string): boolean => {
    const [head, arg] = msg.slice(1).split(/\s+/, 2);
    const cmd = (head ?? "").toLowerCase();
    if (cmd === "fontsize") {
      const n = Number.parseInt(arg ?? "", 10);
      if (!Number.isInteger(n) || n < -3 || n > 5) {
        info(`Uso: {D6A34A}/fontsize [-3 a 5]{E6DFC8} (ahora: ${settings.fontSize})`);
        return true;
      }
      updateSettings({ ...settings, fontSize: n });
      info(`Tamaño del chat: {D6A34A}${n}`);
      return true;
    }
    if (cmd === "pagesize") {
      const n = Number.parseInt(arg ?? "", 10);
      if (!Number.isInteger(n) || n < 10 || n > 20) {
        info(`Uso: {D6A34A}/pagesize [10 a 20]{E6DFC8} (ahora: ${settings.pageSize})`);
        return true;
      }
      updateSettings({ ...settings, pageSize: n });
      info(`Líneas del chat: {D6A34A}${n}`);
      return true;
    }
    if (cmd === "timestamp") {
      updateSettings({ ...settings, timestamp: !settings.timestamp });
      info(`Hora en los mensajes: {D6A34A}${settings.timestamp ? "no" : "sí"}`);
      return true;
    }
    if (cmd === "q" || cmd === "quit") {
      (window as unknown as { cef?: { exitGame?: () => void } }).cef?.exitGame?.();
      return true;
    }
    return false;
  };

  useEffect(() => {
    if (!open) {
      setText("");
      historyPos.current = -1;
      return;
    }
    const focus = () => inputRef.current?.focus();
    focus();
    // omp-cef focuses the browser a frame later; retry once.
    const t = window.setTimeout(focus, 60);
    return () => window.clearTimeout(t);
  }, [open]);

  // Stick to the newest line.
  useLayoutEffect(() => {
    const el = listRef.current;
    if (el) el.scrollTop = el.scrollHeight;
  }, [lines, open]);

  const close = () => {
    setChatOpen(false);
    emit("chat:close");
  };

  // Escape while typing: the server switches GTA's pause menu to "custom" so the
  // key comes here as cef:escape_menu instead of opening the menu.
  const closeRef = useRef(close);
  closeRef.current = close;
  useEffect(() => {
    if (!open) return;
    const onEscape = () => closeRef.current();
    on("cef:escape_menu", onEscape);
    return () => off("cef:escape_menu", onEscape);
  }, [open, on, off]);

  const send = () => {
    const msg = text.trim();
    if (msg) {
      const h = history.current;
      if (h[h.length - 1] !== msg) h.push(msg);
      if (h.length > HISTORY_MAX) h.shift();
      saveHistory(h);
      if (!(msg.startsWith("/") && runLocal(msg))) {
        emit("chat:send", msg);
        if (import.meta.env.DEV) (window as unknown as { __chatDemoSend?: (m: string) => void }).__chatDemoSend?.(msg);
      }
    }
    close();
  };

  const browseHistory = (dir: -1 | 1) => {
    const h = history.current;
    if (!h.length) return;
    if (historyPos.current === -1) {
      if (dir === 1) return;
      draft.current = text;
      historyPos.current = h.length - 1;
    } else {
      historyPos.current += dir;
    }
    if (historyPos.current >= h.length) {
      historyPos.current = -1;
      setText(draft.current);
      return;
    }
    historyPos.current = Math.max(0, historyPos.current);
    setText(h[historyPos.current]);
  };

  const enterDown = useRef(false);
  const onKeyUp = (e: KeyboardEvent<HTMLInputElement>) => {
    if (e.key === "Enter" && enterDown.current) {
      e.preventDefault();
      enterDown.current = false;
      send();
    }
  };

  const onKeyDown = (e: KeyboardEvent<HTMLInputElement>) => {
    if (e.key === "Enter") {
      // Sent on key up: unfocusing on key down let the Enter release reach the
      // game, which answered the dialog a command had just opened (/c).
      e.preventDefault();
      enterDown.current = true;
    } else if (e.key === "Escape") {
      e.preventDefault();
      close();
    } else if (e.key === "ArrowUp") {
      e.preventDefault();
      browseHistory(-1);
    } else if (e.key === "ArrowDown") {
      e.preventDefault();
      browseHistory(1);
    } else if (e.key === "PageUp" || e.key === "PageDown") {
      e.preventDefault();
      const el = listRef.current;
      if (el) el.scrollBy({ top: (e.key === "PageUp" ? -1 : 1) * el.clientHeight * 0.8 });
    }
  };

  const shown = open ? lines : lines.slice(-settings.pageSize);
  const isCommand = text.startsWith("/");

  return (
    <div
      className="fixed left-[1.4vw] top-[1.8vh] z-40 flex flex-col"
      style={{
        fontSize: fontSizeCss(settings.fontSize),
        width: "min(38em, 48vw)",
        pointerEvents: open ? "auto" : "none",
        // Always on screen (no fade); F7 cycles visible / semi-transparent / hidden
        // like SA-MP's chat. Typing always shows it fully.
        opacity: open || mode === 0 ? 1 : mode === 1 ? 0.45 : 0,
      }}
    >
      <div className="relative">
        <div
          ref={listRef}
          className="wz-scroll flex flex-col"
          // Fixed height, same open or closed: opening only adds the input under it.
          // Lines sit at the bottom and push up, like SA-MP's chat.
          style={{
            height: `${settings.pageSize * LINE_HEIGHT}em`,
            overflowY: open ? "auto" : "hidden",
            // Same width with or without the scrollbar, so opening never rewraps lines.
            scrollbarGutter: "stable",
          }}
        >
          {/* mt-auto (not justify-end) keeps the list scrollable when it overflows. */}
          <div className="mt-auto">
            {shown.map((line) => (
              <Line
                key={line.id}
                line={line}
                timestamp={settings.timestamp}
              />
            ))}
          </div>
        </div>
      </div>

      {open ? (
        // Floats under the chat (no layout space): the lines never move when it opens.
        <div className="absolute left-0 right-0" style={{ top: "100%", marginTop: "0.3em" }}>
          <div className="flex items-stretch border border-wz-line bg-[rgba(15,18,13,0.9)]">
            <span
              className="flex shrink-0 items-center justify-center font-wz-display tracking-[0.1em]"
              style={{
                width: "4.2em",
                fontSize: "1.05em",
                background: isCommand ? "#3a2f17" : "#3b4a2c",
                color: isCommand ? "#d6a34a" : "#e6dfc8",
              }}
            >
              {isCommand ? "CMD" : "DECIR"}
            </span>
            <input
              ref={inputRef}
              value={text}
              maxLength={MAX_INPUT}
              onChange={(e) => {
                setText(e.target.value);
                historyPos.current = -1;
              }}
              onKeyDown={onKeyDown}
              onKeyUp={onKeyUp}
              spellCheck={false}
              autoComplete="off"
              placeholder="Escribí un mensaje o /comando"
              className="min-w-0 flex-1 bg-transparent font-wz font-semibold text-wz-cream caret-[#8fae5f] outline-none placeholder:font-normal placeholder:text-wz-text-label"
              style={{ fontSize: "1em", padding: "0.4em 0.6em" }}
            />
            <span className="flex items-center tabular-nums text-wz-text-label" style={{ fontSize: "0.75em", paddingRight: "0.8em" }}>
              {text.length}/{MAX_INPUT}
            </span>
          </div>
        </div>
      ) : null}
    </div>
  );
}
