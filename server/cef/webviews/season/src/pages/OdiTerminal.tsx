import {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
  useSyncExternalStore,
  type PointerEvent,
  type ReactNode,
} from "react";
import { cefEmit } from "@shared/cef";
import {
  dismissOdiEvent,
  dismissOdiUnlock,
  useOdiStore,
  type OdiEventStatus,
  type OdiGroup,
  type OdiItem,
  type OdiSession,
} from "../odiStore";
import { odiSound, unlockOdiAudio } from "../odiSound";
import OdiFolder from "../components/OdiFolder";
import OdiDocViewer from "../components/OdiDocViewer";
import OdiConsole from "../components/OdiConsole";

type WinKind = "folder" | "doc" | "console";

interface Win {
  key: string;
  kind: WinKind;
  title: string;
  group?: OdiGroup;
  docId?: number;
  x: number;
  y: number;
  w: number;
  h: number;
  z: number;
  minimized: boolean;
}

const FOLDERS: Array<{ group: OdiGroup; label: string }> = [
  { group: "lore", label: "EXPEDIENTE INICIAL" },
  { group: "intel", label: "DOCUMENTOS" },
  { group: "signal", label: "TRANSMISIONES" },
  { group: "archive", label: "ARCHIVO PUBLICO" },
];

const EVENT_LABEL: Record<OdiEventStatus, string> = {
  announce: "EVENTO ENTRANTE",
  running: "EVENTO EN CURSO",
  won: "EVENTO COMPLETADO",
  expired: "EVENTO SIN GANADOR",
  cancelled: "EVENTO CANCELADO",
};

const EVENT_RESULT_MS = 12000;

const WIN_SIZE: Record<WinKind, { w: number; h: number }> = {
  folder: { w: 660, h: 380 },
  doc: { w: 640, h: 480 },
  console: { w: 560, h: 320 },
};

function useClock() {
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const t = window.setInterval(() => setNow(new Date()), 1000);
    return () => window.clearInterval(t);
  }, []);
  return now.toLocaleTimeString("es-AR", { hour12: false });
}

/* ------------------------------------------------------------------ boot */

function BootSequence({ session, count, onDone }: { session: OdiSession; count: number; onDone: () => void }) {
  const lines = useMemo(() => {
    const sid = `${session.accountId}-${(session.openedAt % 0xffff).toString(16).toUpperCase().padStart(4, "0")}`;
    return [
      "O.D.I. TERMINAL BIOS 2.71 (C) ORGANIZACION DE INFORMACION DESCENTRALIZADA",
      "",
      "COMPROBANDO MEMORIA .............. 640K OK",
      "ENLACE CIFRADO ................... OK",
      `AUTENTICANDO OPERADOR ............ ${session.operator.toUpperCase()} [${session.clanTag}]`,
      `SESION ........................... #${sid}`,
      `ESTADO ........................... ${session.seasonLabel.toUpperCase()}`,
      `MONTANDO EXPEDIENTE .............. ${count > 0 ? `${count} DOCUMENTO(S)` : "OK"}`,
      "",
      "INICIANDO ENTORNO GRAFICO...",
    ];
  }, [session, count]);
  const [shown, setShown] = useState(0);

  useEffect(() => {
    if (shown === 1) odiSound.post();
    else if (shown > 1 && lines[shown - 1]) odiSound.bootLine();
  }, [shown, lines]);

  useEffect(() => {
    if (shown >= lines.length) {
      const t = window.setTimeout(onDone, 260);
      return () => window.clearTimeout(t);
    }
    const t = window.setTimeout(() => setShown((s) => s + 1), shown === 0 ? 120 : 110);
    return () => window.clearTimeout(t);
  }, [shown, lines.length, onDone]);

  return (
    <div className="absolute inset-0 z-40 cursor-default p-8 text-[14px]" onClick={onDone}>
      {lines.slice(0, shown).map((l, i) => (
        <p key={i} className="odi-glow whitespace-pre">
          {l || "\u00a0"}
        </p>
      ))}
      <span className="odi-cursor" />
      <p className="absolute bottom-6 left-8 text-[12px]" style={{ color: "var(--odi-dim)" }}>
        CLICK PARA OMITIR
      </p>
    </div>
  );
}

/* --------------------------------------------------------------- desktop */

function FolderGlyph({ variant }: { variant: "folder" | "console" }) {
  if (variant === "console") {
    return (
      <svg width="44" height="36" viewBox="0 0 44 36" fill="none" aria-hidden>
        <rect x="1.5" y="1.5" width="41" height="33" stroke="currentColor" strokeWidth="2" />
        <path d="M8 11 L15 17 L8 23" stroke="currentColor" strokeWidth="2.5" />
        <path d="M19 25 H30" stroke="currentColor" strokeWidth="2.5" />
      </svg>
    );
  }
  return (
    <svg width="44" height="36" viewBox="0 0 44 36" fill="none" aria-hidden>
      <path d="M1.5 6.5 V34.5 H42.5 V9.5 H20 L16 4.5 H1.5 Z" stroke="currentColor" strokeWidth="2" />
      <path d="M1.5 13.5 H42.5" stroke="currentColor" strokeWidth="2" />
      <path d="M6 20 H22 M6 25 H30" stroke="currentColor" strokeWidth="1.5" opacity="0.6" />
    </svg>
  );
}

function DesktopIcon({
  label,
  badge,
  variant,
  selected,
  onSelect,
  onOpen,
}: {
  label: string;
  badge?: number;
  variant: "folder" | "console";
  selected: boolean;
  onSelect: () => void;
  onOpen: () => void;
}) {
  return (
    <button
      type="button"
      className="odi-icon relative flex w-[112px] cursor-default flex-col items-center gap-1 p-2 text-center"
      data-selected={selected}
      onClick={(e) => {
        e.stopPropagation();
        if (!selected) odiSound.select();
        onSelect();
      }}
      onDoubleClick={onOpen}
      onKeyDown={(e) => {
        if (e.key === "Enter") onOpen();
      }}
    >
      <FolderGlyph variant={variant} />
      <span className="odi-icon-label px-1 text-[12px] leading-tight">{label}</span>
      {badge ? (
        <span
          className="absolute right-4 top-1 px-1 text-[11px]"
          style={{ background: "var(--odi-accent)", color: "#000" }}
        >
          {badge}
        </span>
      ) : null}
    </button>
  );
}

/* ---------------------------------------------------------------- window */

function WindowFrame({
  win,
  active,
  bounds,
  onFocus,
  onMove,
  onClose,
  onMinimize,
  children,
}: {
  win: Win;
  active: boolean;
  bounds: { w: number; h: number };
  onFocus: () => void;
  onMove: (x: number, y: number) => void;
  onClose: () => void;
  onMinimize: () => void;
  children: ReactNode;
}) {
  const drag = useRef<{ px: number; py: number; x: number; y: number } | null>(null);

  const onPointerDown = (e: PointerEvent<HTMLDivElement>) => {
    if ((e.target as HTMLElement).closest("button")) return;
    onFocus();
    drag.current = { px: e.clientX, py: e.clientY, x: win.x, y: win.y };
    e.currentTarget.setPointerCapture(e.pointerId);
  };

  const onPointerMove = (e: PointerEvent<HTMLDivElement>) => {
    const d = drag.current;
    if (!d) return;
    const x = Math.max(0, Math.min(bounds.w - 120, d.x + e.clientX - d.px));
    const y = Math.max(0, Math.min(bounds.h - 28, d.y + e.clientY - d.py));
    onMove(x, y);
  };

  const endDrag = (e: PointerEvent<HTMLDivElement>) => {
    drag.current = null;
    if (e.currentTarget.hasPointerCapture(e.pointerId)) e.currentTarget.releasePointerCapture(e.pointerId);
  };

  return (
    <div
      className="odi-window-in absolute flex flex-col border"
      style={{
        left: win.x,
        top: win.y,
        width: win.w,
        height: win.h,
        zIndex: win.z,
        display: win.minimized ? "none" : undefined,
        background: "var(--odi-bg)",
        borderColor: active ? "var(--odi-accent)" : "var(--odi-dim)",
        boxShadow: active
          ? "6px 6px 0 rgba(0,0,0,0.6), 0 0 14px var(--odi-accent-faint)"
          : "6px 6px 0 rgba(0,0,0,0.6)",
      }}
      onPointerDownCapture={onFocus}
    >
      <div
        className="flex h-[26px] shrink-0 cursor-move select-none items-center justify-between px-2 text-[12px]"
        style={
          active
            ? { background: "var(--odi-accent)", color: "#000" }
            : { borderBottom: "1px solid var(--odi-dim)", color: "var(--odi-dim)" }
        }
        onPointerDown={onPointerDown}
        onPointerMove={onPointerMove}
        onPointerUp={endDrag}
        onPointerCancel={endDrag}
      >
        <span className="truncate">{win.title}</span>
        <span className="flex shrink-0 gap-1">
          <button type="button" className="px-1 hover:underline" onClick={onMinimize} aria-label="minimizar">
            [_]
          </button>
          <button type="button" className="px-1 hover:underline" onClick={onClose} aria-label="cerrar">
            [X]
          </button>
        </span>
      </div>
      <div className="relative min-h-0 flex-1">{children}</div>
    </div>
  );
}

/* --------------------------------------------------------------- toasts */

function UnlockToasts({ onOpen }: { onOpen: (docId: number) => void }) {
  const { unlocks } = useOdiStore();
  const lastKey = useRef(0);

  useEffect(() => {
    const newest = unlocks[unlocks.length - 1];
    if (newest && newest.key > lastKey.current) {
      lastKey.current = newest.key;
      odiSound.granted();
    }
  }, [unlocks]);

  useEffect(() => {
    if (unlocks.length === 0) return;
    const oldest = unlocks[0];
    const t = window.setTimeout(() => dismissOdiUnlock(oldest.key), 6500);
    return () => window.clearTimeout(t);
  }, [unlocks]);

  return (
    <div className="pointer-events-none absolute right-4 top-12 z-[45] flex w-[300px] flex-col gap-2">
      {unlocks.map((u) => (
        <button
          key={u.key}
          type="button"
          className="odi-toast-in pointer-events-auto border p-3 text-left text-[12px]"
          style={{ background: "var(--odi-bg)", borderColor: "var(--odi-accent)" }}
          onClick={() => {
            dismissOdiUnlock(u.key);
            onOpen(u.docId);
          }}
        >
          <p className="odi-glow">&gt;&gt; ACCESO CONCEDIDO</p>
          <p className="mt-1">
            {u.code} {u.fragment > 0 ? `:: FRAGMENTO ${u.fragment}` : ":: DOCUMENTO COMPLETO"}
          </p>
          <p className="mt-1" style={{ color: "var(--odi-dim)" }}>
            CLICK PARA ABRIR
          </p>
        </button>
      ))}
    </div>
  );
}

/* ---------------------------------------------------------- event banner */

function formatCountdown(ms: number) {
  const secs = Math.max(0, Math.ceil(ms / 1000));
  return `${String(Math.floor(secs / 60)).padStart(2, "0")}:${String(secs % 60).padStart(2, "0")}`;
}

function EventBanner({ fallback }: { fallback: string }) {
  const { event } = useOdiStore();
  const [now, setNow] = useState(() => Date.now());
  const lastKey = useRef(0);
  const live = event?.status === "running" || event?.status === "announce";

  useEffect(() => {
    if (!event || event.key <= lastKey.current) return;
    lastKey.current = event.key;
    if (event.status === "won") odiSound.granted();
    else if (event.status === "running" || event.status === "announce") odiSound.post();
    else odiSound.denied();
  }, [event]);

  useEffect(() => {
    if (!event) return;
    if (live) {
      setNow(Date.now());
      const t = window.setInterval(() => setNow(Date.now()), 1000);
      return () => window.clearInterval(t);
    }
    const t = window.setTimeout(() => dismissOdiEvent(event.key), EVENT_RESULT_MS);
    return () => window.clearTimeout(t);
  }, [event, live]);

  if (!event) {
    return (
      <span className="hidden truncate lg:block" style={{ color: "var(--odi-dim)" }}>
        {fallback}
      </span>
    );
  }

  const label = EVENT_LABEL[event.status];
  let text = `${label} :: ${event.title}`;
  if (event.status === "announce") text = `${label} :: ${formatCountdown(event.endsAt - now)}`;
  else if (event.status === "running") text = `${label} :: ${event.title} :: ${formatCountdown(event.endsAt - now)}`;
  else if (event.status === "won" && event.detail) text = `${label} :: ${event.title} :: [${event.detail}]`;

  return (
    <span
      key={event.key}
      className={`odi-event-in min-w-0 truncate px-2 ${live ? "odi-glow odi-event-live" : ""}`}
      style={live ? { border: "1px solid var(--odi-accent)" } : { color: "var(--odi-dim)" }}
    >
      {live ? "\u25a0 " : ""}
      {text}
    </span>
  );
}

/* ------------------------------------------------------------------ main */

export default function OdiTerminal({ onClose }: { onClose: () => void }) {
  const { session, items, listLoading, docs } = useOdiStore();
  const [booted, setBooted] = useState(false);
  const [closing, setClosing] = useState(false);
  const [wins, setWins] = useState<Win[]>([]);
  const [activeKey, setActiveKey] = useState<string | null>(null);
  const [selectedIcon, setSelectedIcon] = useState<string | null>(null);
  const [bounds, setBounds] = useState({ w: 1000, h: 560 });
  const desktopRef = useRef<HTMLDivElement>(null);
  const zSeq = useRef(10);
  const clock = useClock();

  const muted = useSyncExternalStore(odiSound.subscribe, odiSound.isMuted);

  useEffect(() => {
    cefEmit("odi:ready");
    odiSound.powerOn();
  }, []);

  useEffect(() => {
    const el = desktopRef.current;
    if (!el) return;
    const measure = () => setBounds({ w: el.clientWidth, h: el.clientHeight });
    measure();
    const ro = new ResizeObserver(measure);
    ro.observe(el);
    return () => ro.disconnect();
  }, []);

  const requestClose = useCallback(() => {
    if (closing) return;
    setClosing(true);
    odiSound.powerOff();
    window.setTimeout(onClose, 240);
  }, [closing, onClose]);

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        e.preventDefault();
        requestClose();
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [requestClose]);

  const openWin = useCallback(
    (spec: Omit<Win, "x" | "y" | "w" | "h" | "z" | "minimized">) => {
      const z = ++zSeq.current;
      odiSound.windowOpen();
      setWins((prev) => {
        const existing = prev.find((w) => w.key === spec.key);
        if (existing) return prev.map((w) => (w.key === spec.key ? { ...w, z, minimized: false } : w));
        const size = WIN_SIZE[spec.kind];
        const w = Math.min(size.w, bounds.w - 24);
        const h = Math.min(size.h, bounds.h - 24);
        const offset = (prev.length % 6) * 26;
        const x = Math.max(0, Math.min(bounds.w - w, 140 + offset));
        const y = Math.max(0, Math.min(bounds.h - h, 18 + offset));
        return [...prev, { ...spec, x, y, w, h, z, minimized: false }];
      });
      setActiveKey(spec.key);
    },
    [bounds]
  );

  const openFolder = useCallback(
    (group: OdiGroup) => {
      const label = FOLDERS.find((f) => f.group === group)?.label ?? group;
      openWin({ key: `folder:${group}`, kind: "folder", title: `C:\\ODI\\${label.replace(/ /g, "_")}`, group });
    },
    [openWin]
  );

  const openDoc = useCallback(
    (item: OdiItem) => {
      openWin({ key: `doc:${item.id}`, kind: "doc", title: `${item.code}.DOC`, docId: item.id });
    },
    [openWin]
  );

  const openDocById = useCallback(
    (docId: number) => {
      const item = items.find((i) => i.id === docId);
      if (item) openDoc(item);
    },
    [items, openDoc]
  );

  const openConsole = useCallback(() => {
    openWin({ key: "console", kind: "console", title: "C:\\ODI\\SHELL.EXE" });
  }, [openWin]);

  const finishBoot = useCallback(() => {
    setBooted((was) => {
      if (!was) window.setTimeout(() => openFolder("lore"), 120);
      return true;
    });
  }, [openFolder]);

  const focusWin = (key: string) => {
    const z = ++zSeq.current;
    setWins((prev) => prev.map((w) => (w.key === key ? { ...w, z, minimized: false } : w)));
    setActiveKey(key);
  };

  const closeWin = (key: string) => {
    odiSound.windowClose();
    setWins((prev) => prev.filter((w) => w.key !== key));
    setActiveKey((k) => (k === key ? null : k));
  };

  const minimizeWin = (key: string) => {
    odiSound.windowClose();
    setWins((prev) => prev.map((w) => (w.key === key ? { ...w, minimized: true } : w)));
    setActiveKey((k) => (k === key ? null : k));
  };

  const moveWin = (key: string, x: number, y: number) => {
    setWins((prev) => prev.map((w) => (w.key === key ? { ...w, x, y } : w)));
  };

  if (!session) {
    return <div className="fixed inset-0" style={{ background: "rgba(0,0,0,0.7)" }} />;
  }

  const counts = (group: OdiGroup) =>
    items.filter((i) => i.group === group && i.access !== "locked" && !i.seen).length;
  const unseenTotal = items.filter((i) => i.access !== "locked" && !i.seen).length;

  const renderBody = (win: Win) => {
    if (win.kind === "folder" && win.group) {
      return <OdiFolder group={win.group} items={items} loading={listLoading} onOpenDoc={openDoc} />;
    }
    if (win.kind === "doc" && win.docId != null) {
      const item = items.find((i) => i.id === win.docId);
      if (!item) {
        return <p className="p-4" style={{ color: "var(--odi-dim)" }}>DOCUMENTO NO DISPONIBLE.</p>;
      }
      return <OdiDocViewer item={item} doc={docs[item.id]} session={session} />;
    }
    return (
      <OdiConsole
        session={session}
        items={items}
        focused={activeKey === win.key}
        onOpenDoc={openDoc}
        onExit={requestClose}
      />
    );
  };

  return (
    <div
      className="odi-root fixed inset-0 flex items-center justify-center"
      onPointerDownCapture={unlockOdiAudio}
      style={{ background: "rgba(0, 0, 0, 0.78)" }}
    >
      <div className="odi-bezel relative rounded-[22px] p-[18px] pb-[34px]" style={{ width: "min(1240px, 95vw)", height: "min(790px, 92vh)" }}>
        <div
          className={`odi-screen relative h-full w-full overflow-hidden rounded-[14px] ${closing ? "odi-power-off" : "odi-power-on"}`}
        >
          <div className="odi-vignette" />

          {!booted ? (
            <BootSequence session={session} count={items.length} onDone={finishBoot} />
          ) : null}

          <div
            className="absolute inset-0 flex flex-col transition-opacity duration-300"
            style={{ opacity: booted ? 1 : 0, pointerEvents: booted ? "auto" : "none" }}
          >
            {/* top bar */}
            <div className="odi-line flex h-[34px] shrink-0 items-center justify-between gap-4 border-b px-3 text-[12px]">
              <span className="odi-glow truncate">O.D.I. // ORGANIZACION DE INFORMACION DESCENTRALIZADA</span>
              <EventBanner fallback={`${session.seasonLabel.toUpperCase()} :: ${session.chapterLabel.toUpperCase()}`} />
              <span className="flex shrink-0 items-center gap-2">
                <span style={{ color: "var(--odi-dim)" }}>
                  {session.operator.toUpperCase()} [{session.clanTag}]
                </span>
                <button type="button" className="odi-btn" onClick={() => odiSound.setMuted(!muted)}>
                  SONIDO: {muted ? "OFF" : "ON"}
                </button>
                <button type="button" className="odi-btn" onClick={requestClose}>
                  APAGAR
                </button>
              </span>
            </div>

            {/* desktop */}
            <div
              ref={desktopRef}
              className="relative min-h-0 flex-1"
              onClick={() => setSelectedIcon(null)}
            >
              <div className="absolute left-3 top-3 z-[1] flex flex-col gap-2">
                {FOLDERS.map((f) => (
                  <DesktopIcon
                    key={f.group}
                    label={f.label}
                    badge={counts(f.group)}
                    variant="folder"
                    selected={selectedIcon === f.group}
                    onSelect={() => setSelectedIcon(f.group)}
                    onOpen={() => openFolder(f.group)}
                  />
                ))}
                <DesktopIcon
                  label="TERMINAL"
                  variant="console"
                  selected={selectedIcon === "console"}
                  onSelect={() => setSelectedIcon("console")}
                  onOpen={openConsole}
                />
              </div>

              {!session.seasonActive ? (
                <p
                  className="pointer-events-none absolute bottom-3 right-4 text-right text-[12px]"
                  style={{ color: "var(--odi-dim)" }}
                >
                  SIN OPERACION ACTIVA. SOLO LECTURA DE ARCHIVO.
                </p>
              ) : null}

              {wins.map((win) => (
                <WindowFrame
                  key={win.key}
                  win={win}
                  active={activeKey === win.key}
                  bounds={bounds}
                  onFocus={() => {
                    if (activeKey !== win.key) focusWin(win.key);
                  }}
                  onMove={(x, y) => moveWin(win.key, x, y)}
                  onClose={() => closeWin(win.key)}
                  onMinimize={() => minimizeWin(win.key)}
                >
                  {renderBody(win)}
                </WindowFrame>
              ))}
            </div>

            {/* taskbar */}
            <div className="odi-line flex h-[34px] shrink-0 items-center gap-2 border-t px-2 text-[12px]">
              <span className="odi-glow px-1">ODI&gt;</span>
              <div className="flex min-w-0 flex-1 gap-1 overflow-hidden">
                {wins.map((win) => (
                  <button
                    key={win.key}
                    type="button"
                    className="odi-btn max-w-[180px] truncate"
                    data-active={activeKey === win.key && !win.minimized}
                    style={win.minimized ? { color: "var(--odi-dim)" } : undefined}
                    onClick={() => (activeKey === win.key && !win.minimized ? minimizeWin(win.key) : focusWin(win.key))}
                  >
                    {win.title.split("\\").pop()}
                  </button>
                ))}
              </div>
              <span className="shrink-0" style={{ color: "var(--odi-dim)" }}>
                DOCS {items.length} | NUEVOS {unseenTotal} | {clock}
              </span>
            </div>
          </div>

          {booted ? <UnlockToasts onOpen={openDocById} /> : null}
        </div>

        <div className="absolute bottom-[9px] left-0 right-0 flex items-center justify-center gap-3 text-[10px] tracking-[0.35em] text-[#6b6c62]">
          <span>ODI-TX 9000</span>
          <span className="inline-block h-[6px] w-[6px] rounded-full" style={{ background: closing ? "#3a3a32" : "var(--odi-accent)", boxShadow: closing ? "none" : "0 0 6px var(--odi-accent)" }} />
        </div>
      </div>
    </div>
  );
}
