import { useEffect, useMemo, useRef, useState } from "react";
import { useCef } from "@shared/CefProvider";
import { Button, KeyHints } from "@shared/ui";

type ClassId =
  | "assault"
  | "support"
  | "antiair"
  | "antitank"
  | "engineer"
  | "sniper"
  | "pilot"
  | "pilot_transport";

interface ClassCommand {
  cmd: string;
  note: string;
}

interface ClassWeapon {
  name: string;
  ammo: string;
}

interface ClassMeta {
  id: ClassId;
  name: string;
  tag: string;
  desc: string;
  commands: ClassCommand[];
  weapons: ClassWeapon[];
}

interface ClassRuntime {
  available: number;
  limit: number;
  disabled: boolean;
}

interface ClassRow extends ClassMeta, ClassRuntime {}

interface ClassPayload {
  specialties: boolean;
  online: number;
  forceStay: boolean;
  rows: ClassRuntime[];
}

const CLASS_META: ClassMeta[] = [
  {
    id: "assault",
    name: "Asalto",
    tag: "Infantería",
    desc: "Línea de frente. Fusil de asalto y granadas para combates cercanos y medios.",
    commands: [],
    weapons: [
      { name: "M4", ammo: "200" },
      { name: "Silenced", ammo: "240" },
      { name: "Granada", ammo: "2" },
      { name: "Cuchillo", ammo: "-" },
    ],
  },
  {
    id: "support",
    name: "Apoyo",
    tag: "Infantería",
    desc: "Soporte de escuadra. Más munición y granadas; reabastece aliados a corta distancia.",
    commands: [
      { cmd: "/curar", note: "cura a un aliado cercano" },
      { cmd: "/darm", note: "da munición a un aliado cercano" },
      { cmd: "/reparar", note: "repara el vehículo de un aliado" },
      { cmd: "/darplacas", note: "da placas de armadura a un aliado" },
    ],
    weapons: [
      { name: "AK-47", ammo: "300" },
      { name: "Silenced", ammo: "120" },
      { name: "Granada", ammo: "4" },
      { name: "Cuchillo", ammo: "-" },
    ],
  },
  {
    id: "antiair",
    name: "Antiaéreo",
    tag: "Infantería",
    desc: "Minigun para derribar helicópteros y aeronaves a corta distancia.",
    commands: [],
    weapons: [
      { name: "AK-47", ammo: "200" },
      { name: "Minigun", ammo: "10k" },
      { name: "Silenced", ammo: "120" },
      { name: "Granada", ammo: "2" },
    ],
  },
  {
    id: "antitank",
    name: "Antitanque",
    tag: "Infantería",
    desc: "Cohetes contra blindados y posiciones fortificadas.",
    commands: [],
    weapons: [
      { name: "AK-47", ammo: "200" },
      { name: "RPG", ammo: "10" },
      { name: "Silenced", ammo: "120" },
      { name: "Granada", ammo: "2" },
    ],
  },
  {
    id: "engineer",
    name: "Ingeniero",
    tag: "Especialidad",
    desc: "Cupo limitado por clan. Shotgun; tanque con rama blindada y especialidades activas.",
    commands: [
      { cmd: "/v", note: "tanque Rhino (rama blindada + especialidades)" },
      { cmd: "/mor", note: "2 por vida. Marca el mapa y dispara" },
    ],
    weapons: [
      { name: "Shotgun", ammo: "35" },
      { name: "Silenced", ammo: "240" },
      { name: "Granada", ammo: "2" },
      { name: "Cuchillo", ammo: "-" },
    ],
  },
  {
    id: "sniper",
    name: "Francotirador",
    tag: "Especialidad",
    desc: "Cupo limitado. Combate a larga distancia; menos munición de precisión.",
    commands: [],
    weapons: [
      { name: "Sniper", ammo: "20" },
      { name: "MP5", ammo: "120" },
      { name: "Cuchillo", ammo: "-" },
    ],
  },
  {
    id: "pilot",
    name: "Piloto de combate",
    tag: "Especialidad",
    desc: "Cupo limitado. Aeronaves de combate (rama aérea + especialidades). Bombas en bombardero.",
    commands: [
      { cmd: "/v", note: "aeronaves de combate / bombardero" },
      { cmd: "N", note: "Rustler/Nevada: lanzar bombas (altura 50m+)" },
      { cmd: "/rb", note: "reabastecer bombas en base o zona de clan" },
    ],
    weapons: [
      { name: "MP5", ammo: "150" },
      { name: "Silenced", ammo: "120" },
      { name: "Cuchillo", ammo: "-" },
    ],
  },
  {
    id: "pilot_transport",
    name: "Piloto de transporte",
    tag: "Especialidad",
    desc: "Cupo limitado. Transporte aéreo, UAV y suministros (rama aérea).",
    commands: [
      { cmd: "/v", note: "aeronaves de transporte / apoyo / UAV" },
      { cmd: "Dodo", note: "UAV automático: marcadores enemigos en rojo" },
      { cmd: "/plataforma", note: "plataforma en Maverick (cualquier conductor)" },
      { cmd: "N", note: "Andromada: lanzar suministros (altura 50m+)" },
      { cmd: "/rb", note: "reabastecer cargas de suministros en base o zona" },
      { cmd: "/carga", note: "recoger crate de suministros del clan" },
    ],
    weapons: [
      { name: "MP5", ammo: "150" },
      { name: "Silenced", ammo: "120" },
      { name: "Cuchillo", ammo: "-" },
    ],
  },
];

function parsePayload(raw: string): ClassPayload {
  const lines = raw
    .split(/[;\n\r]+/)
    .map((l) => l.trim())
    .filter(Boolean);

  const [head = "0|0|0", ...rest] = lines;
  const [specRaw = "0", onlineRaw = "0", forceRaw = "0"] = head.split("|");

  const byId = new Map<string, ClassRuntime>();
  for (const line of rest) {
    const [id = "", av = "-1", lim = "-1", dis = "0"] = line.split("|");
    byId.set(id, {
      available: parseInt(av, 10),
      limit: parseInt(lim, 10),
      disabled: dis === "1",
    });
  }

  const rows = CLASS_META.map((meta) => {
    const runtime = byId.get(meta.id);
    return (
      runtime ?? {
        available: -1,
        limit: -1,
        disabled: false,
      }
    );
  });

  return {
    specialties: specRaw === "1",
    online: parseInt(onlineRaw, 10) || 0,
    forceStay: forceRaw === "1",
    rows,
  };
}

function slotLabel(row: ClassRow): { text: string; color: string } {
  if (row.disabled) return { text: "Desactivada", color: "#75776a" };
  if (row.limit < 0) return { text: "Sin límite", color: "#8fae5f" };
  if (row.available <= 0) return { text: "Completa", color: "#c0574a" };
  return { text: `${row.available} de ${row.limit} libres`, color: "#8fae5f" };
}

function canSelect(row: ClassRow): boolean {
  if (row.disabled) return false;
  if (row.limit >= 0 && row.available <= 0) return false;
  return true;
}

export default function ClassSelect({
  initialPayload = null,
}: {
  initialPayload?: string | null;
}) {
  const { emit, on, off, isReady } = useCef();
  const [visible, setVisible] = useState(initialPayload != null);
  const [payload, setPayload] = useState<ClassPayload>(() =>
    parsePayload(initialPayload ?? "0|0|0")
  );
  const [selectedIdx, setSelected] = useState(0);
  const focusTrapRef = useRef<HTMLInputElement>(null);
  const listRef = useRef<HTMLDivElement>(null);
  const itemRefs = useRef<(HTMLButtonElement | null)[]>([]);
  const selectedIdxRef = useRef(0);
  const forceStayRef = useRef(false);
  const classesRef = useRef<ClassRow[]>([]);

  const classes: ClassRow[] = useMemo(
    () =>
      CLASS_META.map((meta, i) => ({
        ...meta,
        ...payload.rows[i],
      })),
    [payload]
  );

  selectedIdxRef.current = selectedIdx;
  forceStayRef.current = payload.forceStay;
  classesRef.current = classes;

  const focusTrap = () => {
    focusTrapRef.current?.focus({ preventScroll: true });
  };

  const requestClose = () => {
    emit("class:close");
    if (!forceStayRef.current) setVisible(false);
  };

  const requestSelect = (idx: number) => {
    const row = classesRef.current[idx];
    if (!row || !canSelect(row)) return;
    emit("class:select", row.id);
  };

  useEffect(() => {
    const el = itemRefs.current[selectedIdx];
    if (!el) return;
    el.scrollIntoView({ block: "nearest", inline: "nearest" });
  }, [selectedIdx]);

  useEffect(() => {
    const handleInit = (raw: unknown) => {
      const next = parsePayload(String(raw ?? ""));
      setPayload(next);
      setVisible(true);
      setSelected((prev) => {
        const rows = CLASS_META.map((meta, i) => ({
          ...meta,
          ...next.rows[i],
        }));
        if (rows[prev] && canSelect(rows[prev])) return prev;
        const first = rows.findIndex(canSelect);
        return first >= 0 ? first : 0;
      });
    };

    const handleClose = () => {
      setVisible(false);
    };

    const handleConfirm = () => {
      requestSelect(selectedIdxRef.current);
    };

    on("class:init", handleInit);
    on("class:close", handleClose);
    on("class:confirm", handleConfirm);
    return () => {
      off("class:init", handleInit);
      off("class:close", handleClose);
      off("class:confirm", handleConfirm);
    };
  }, [on, off, emit]);

  useEffect(() => {
    if (!isReady || !visible) return;
    let cancelled = false;
    const outer = requestAnimationFrame(() => {
      requestAnimationFrame(() => {
        if (cancelled) return;
        emit("class:ready");
        focusTrap();
        window.setTimeout(focusTrap, 50);
        window.setTimeout(focusTrap, 150);
      });
    });
    return () => {
      cancelled = true;
      cancelAnimationFrame(outer);
    };
  }, [isReady, emit, visible]);

  useEffect(() => {
    if (!visible) return;

    const move = (delta: number) => {
      const list = classesRef.current;
      if (!list.length) return;
      const i = (selectedIdxRef.current + delta + list.length) % list.length;
      setSelected(i);
    };

    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        e.preventDefault();
        e.stopPropagation();
        requestClose();
        return;
      }
      if (e.key === "ArrowDown" || e.key === "s" || e.key === "S") {
        e.preventDefault();
        e.stopPropagation();
        move(1);
        return;
      }
      if (e.key === "ArrowUp" || e.key === "w" || e.key === "W") {
        e.preventDefault();
        e.stopPropagation();
        move(-1);
        return;
      }
      // Enter often never reaches CEF; Space is the reliable confirm path.
      if (e.key === "Enter" || e.key === " " || e.code === "NumpadEnter") {
        e.preventDefault();
        e.stopPropagation();
        requestSelect(selectedIdxRef.current);
      }
    };

    window.addEventListener("keydown", onKey, true);
    const trap = focusTrapRef.current;
    trap?.addEventListener("keydown", onKey);
    return () => {
      window.removeEventListener("keydown", onKey, true);
      trap?.removeEventListener("keydown", onKey);
    };
  }, [visible, emit]);

  if (!visible) return null;

  const selected = classes[selectedIdx] ?? classes[0];
  const slot = selected ? slotLabel(selected) : { text: "", color: "" };
  const selectDisabled = !selected || !canSelect(selected);

  return (
    <div className="fixed inset-0 z-10 flex items-center justify-center font-wz text-wz-cream outline-none">
      <input
        ref={focusTrapRef}
        type="text"
        inputMode="none"
        autoComplete="off"
        autoCorrect="off"
        spellCheck={false}
        aria-label="Class select keyboard focus"
        value=""
        onChange={() => {}}
        className="absolute left-0 top-0 m-0 h-px w-px border-0 p-0 opacity-0"
      />

      <div
        className="wz-in relative grid overflow-hidden border border-wz-line bg-wz-ink"
        style={{
          width: "min(940px, calc(100vw - 48px))",
          height: "min(580px, calc(100vh - 48px))",
          gridTemplateRows: "auto 1fr auto",
          boxShadow: "0 28px 80px rgba(0,0,0,0.6)",
        }}
        role="dialog"
        aria-label="Elegí tu clase"
      >
        <header className="flex items-end justify-between border-b border-wz-line px-7 pb-4 pt-5">
          <h1 className="m-0 font-wz-display text-[40px] leading-none tracking-[0.03em]">Elegí tu clase</h1>
          <div className="text-[13px] text-wz-text-muted">
            Especialidades{" "}
            <strong className="font-semibold" style={{ color: payload.specialties ? "#8fae5f" : "#d6a34a" }}>
              {payload.specialties ? "activas" : "inactivas"}
            </strong>
            {" · "}
            <span className="tabular-nums">{payload.online}</span> en línea
          </div>
        </header>

        <div className="grid min-h-0 min-w-0 overflow-x-hidden" style={{ gridTemplateColumns: "300px minmax(0, 1fr)" }}>
          <div
            ref={listRef}
            className="wz-scroll content-start border-r border-wz-line"
            role="listbox"
            aria-label="Clases"
          >
            {classes.map((row, i) => {
              const s = slotLabel(row);
              const active = i === selectedIdx;
              return (
                <button
                  key={row.id}
                  ref={(node) => {
                    itemRefs.current[i] = node;
                  }}
                  type="button"
                  tabIndex={-1}
                  role="option"
                  aria-selected={active}
                  disabled={row.disabled}
                  onClick={() => setSelected(i)}
                  className={`grid w-full gap-0.5 border-b border-wz-line px-6 py-3 text-left transition-colors duration-100 disabled:cursor-not-allowed disabled:opacity-40 ${
                    active ? "bg-wz-ink2" : "hover:bg-wz-ink2"
                  }`}
                  style={{ boxShadow: active ? "inset 3px 0 0 #e6dfc8" : "none" }}
                >
                  <span className="truncate font-wz-display text-[26px] leading-none tracking-[0.03em] text-wz-cream">
                    {row.name}
                  </span>
                  <span className="flex items-center justify-between gap-2 text-[12px]">
                    <span className="text-wz-text-label">{row.tag}</span>
                    <span className="whitespace-nowrap" style={{ color: s.color }}>
                      {s.text}
                    </span>
                  </span>
                </button>
              );
            })}
          </div>

          <div className="wz-scroll flex min-w-0 flex-col gap-5 px-8 py-6">
            {selected && (
              <>
                <div>
                  <div className="mb-1 text-[13px] font-semibold uppercase tracking-[0.14em] text-wz-amber">
                    {selected.tag}
                    {selected.limit >= 0 ? <span className="text-wz-text-muted"> · {slot.text}</span> : null}
                  </div>
                  <h2 className="m-0 font-wz-display text-[64px] leading-[0.9] tracking-[0.02em] text-wz-cream">
                    {selected.name}
                  </h2>
                  <p className="mt-3 max-w-[50ch] text-[15px] leading-relaxed text-wz-text-muted">
                    {selected.desc}
                    {selected.disabled ? " Requiere especialidades activas (20 jugadores o más)." : ""}
                  </p>
                </div>

                <div>
                  <h3 className="mb-2 text-[12px] font-semibold text-wz-text-label">Comandos</h3>
                  {selected.commands.length === 0 ? (
                    <p className="m-0 text-[14px] text-wz-text-muted">Esta clase no tiene comandos propios.</p>
                  ) : (
                    <dl className="m-0 grid grid-cols-[auto_1fr] gap-x-4 gap-y-1.5 text-[14px]">
                      {selected.commands.map((c) => (
                        <div key={c.cmd} className="contents">
                          <dt className="font-semibold text-wz-cream">{c.cmd}</dt>
                          <dd className="m-0 text-wz-text-muted">{c.note}</dd>
                        </div>
                      ))}
                    </dl>
                  )}
                </div>

                <div className="mt-auto">
                  <h3 className="mb-2 text-[12px] font-semibold text-wz-text-label">Equipamiento</h3>
                  <div className="grid grid-cols-4 border border-wz-line">
                    {selected.weapons.map((w) => (
                      <div key={w.name} className="border-r border-wz-line px-4 py-3 last:border-r-0">
                        <div className="font-wz-display text-[24px] leading-none tracking-[0.03em]">{w.name}</div>
                        <div className="mt-1 text-[12px] tabular-nums text-wz-text-muted">
                          {w.ammo === "-" ? "Cuerpo a cuerpo" : `Munición ${w.ammo}`}
                        </div>
                      </div>
                    ))}
                  </div>
                </div>
              </>
            )}
          </div>
        </div>

        <footer className="flex items-center justify-between gap-4 border-t border-wz-line px-7 py-3">
          <KeyHints keys={[["W/S", "Elegir"], ["Espacio", "Confirmar"], ["Esc", "Cerrar"]]} />
          <div className="flex gap-2">
            <Button onClick={requestClose}>Salir</Button>
            <Button tone="primary" disabled={selectDisabled} onClick={() => requestSelect(selectedIdx)} className="min-w-[160px]">
              Seleccionar
            </Button>
          </div>
        </footer>
      </div>
    </div>
  );
}