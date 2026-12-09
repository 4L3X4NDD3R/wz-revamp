import { useEffect, useMemo, useRef, useState } from "react";
import { Button, Figure, FocusTrap, Overlay, Panel } from "@shared/ui";
import { useCef } from "@shared/CefProvider";

interface StatsData {
  name: string;
  kills: number;
  deaths: number;
  kd: string;
  captures: number;
  playtime: number;
  score: number;
  money: number;
  clan: string;
  rank: string;
  nick: string;
  className: string;
  vip: number;
  streak: number;
  bestStreak: number;
  heals: number;
  ammo: number;
  card: string;
}

interface StatsRow {
  label: string;
  value: string;
}

interface StatsSection {
  title: string;
  rows: StatsRow[];
}

const EMPTY_STATS: StatsData = {
  name: "",
  kills: 0,
  deaths: 0,
  kd: "0.00",
  captures: 0,
  playtime: 0,
  score: 0,
  money: 0,
  clan: "Sin clan",
  rank: "-",
  nick: "-",
  className: "Sin clase",
  vip: 0,
  streak: 0,
  bestStreak: 0,
  heals: 0,
  ammo: 0,
  card: "-",
};

function parseStatsPayload(raw: string): StatsData {
  const data: StatsData = { ...EMPTY_STATS };
  if (!raw) return data;

  for (const entry of raw.split(";")) {
    if (!entry) continue;
    const sep = entry.indexOf("|");
    if (sep < 0) continue;
    const key = entry.slice(0, sep);
    const value = entry.slice(sep + 1);
    switch (key) {
      case "name":
        data.name = value;
        break;
      case "kills":
        data.kills = Number.parseInt(value, 10) || 0;
        break;
      case "deaths":
        data.deaths = Number.parseInt(value, 10) || 0;
        break;
      case "kd":
        data.kd = value || "0.00";
        break;
      case "captures":
        data.captures = Number.parseInt(value, 10) || 0;
        break;
      case "playtime":
        data.playtime = Number.parseInt(value, 10) || 0;
        break;
      case "score":
        data.score = Number.parseInt(value, 10) || 0;
        break;
      case "money":
        data.money = Number.parseInt(value, 10) || 0;
        break;
      case "clan":
        data.clan = value || "Sin clan";
        break;
      case "rank":
        data.rank = value || "-";
        break;
      case "nick":
        data.nick = value || "-";
        break;
      case "class":
        data.className = value || "Sin clase";
        break;
      case "vip":
        data.vip = Number.parseInt(value, 10) || 0;
        break;
      case "streak":
        data.streak = Number.parseInt(value, 10) || 0;
        break;
      case "beststreak":
        data.bestStreak = Number.parseInt(value, 10) || 0;
        break;
      case "heals":
        data.heals = Number.parseInt(value, 10) || 0;
        break;
      case "ammo":
        data.ammo = Number.parseInt(value, 10) || 0;
        break;
      case "card":
        data.card = value || "-";
        break;
    }
  }
  return data;
}

function formatMoney(value: number): string {
  return `$${value.toLocaleString("en-US")}`;
}

function formatPlaytimeHours(seconds: number): string {
  return `${(seconds / 3600).toFixed(1)} h`;
}

function buildSections(data: StatsData): StatsSection[] {
  return [
    {
      title: "Combate",
      rows: [
        { label: "Kills", value: String(data.kills) },
        { label: "Muertes", value: String(data.deaths) },
        { label: "K/D", value: data.kd },
        { label: "Capturas", value: String(data.captures) },
        { label: "Streak actual", value: String(data.streak) },
        { label: "Mejor streak", value: String(data.bestStreak) },
        { label: "Score", value: String(data.score) },
      ],
    },
    {
      title: "Apoyo",
      rows: [
        { label: "Curaciones", value: String(data.heals) },
        { label: "Munición dada", value: String(data.ammo) },
      ],
    },
    {
      title: "Perfil",
      rows: [
        { label: "Clase", value: data.className },
        { label: "VIP", value: data.vip >= 1 ? "Sí" : "No" },
        { label: "Banner", value: data.card },
        { label: "Tiempo", value: formatPlaytimeHours(data.playtime) },
        { label: "Dinero", value: formatMoney(data.money) },
        { label: "Clan", value: data.clan },
        { label: "Rango", value: data.rank },
        { label: "Apodo", value: data.nick },
      ],
    },
  ];
}

export default function StatsPanel({
  initialPayload = null,
}: {
  initialPayload?: string | null;
}) {
  const { emit, on, off, isReady } = useCef();
  const [visible, setVisible] = useState(initialPayload != null);
  const [data, setData] = useState<StatsData>(() =>
    parseStatsPayload(initialPayload ?? "")
  );
  const focusTrapRef = useRef<HTMLInputElement>(null);

  const focusTrap = () => {
    focusTrapRef.current?.focus({ preventScroll: true });
  };

  const handleClose = () => {
    emit("stats:close");
    setVisible(false);
  };

  useEffect(() => {
    if (initialPayload == null) return;
    setData(parseStatsPayload(initialPayload));
    setVisible(true);
  }, [initialPayload]);

  useEffect(() => {
    if (!isReady) return;

    const onInit = (payload: unknown) => {
      setData(parseStatsPayload(String(payload ?? "")));
      setVisible(true);
    };
    const onClose = () => setVisible(false);

    on("stats:init", onInit);
    on("stats:close", onClose);

    let cancelled = false;
    requestAnimationFrame(() => {
      requestAnimationFrame(() => {
        if (!cancelled) emit("stats:ready");
      });
    });

    return () => {
      cancelled = true;
      off("stats:init", onInit);
      off("stats:close", onClose);
    };
  }, [isReady, on, off, emit]);

  useEffect(() => {
    if (!visible) return;
    focusTrap();
    const onPointerUp = () => window.setTimeout(focusTrap, 0);
    window.addEventListener("pointerup", onPointerUp);
    return () => window.removeEventListener("pointerup", onPointerUp);
  }, [visible]);

  useEffect(() => {
    if (!visible) return;

    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape" || e.key === "n" || e.key === "N") {
        e.preventDefault();
        e.stopPropagation();
        emit("stats:close");
        setVisible(false);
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

  const sections = useMemo(() => buildSections(data), [data]);

  if (!visible) return null;

  // Combat figures go on top; the rest stays as a two-column detail list.
  const detail = sections.map((s) =>
    s.title === "Combate"
      ? { ...s, rows: s.rows.filter((r) => !["Kills", "Muertes", "K/D", "Score"].includes(r.label)) }
      : s
  );

  return (
    <Overlay>
      <FocusTrap inputRef={focusTrapRef} />
      <Panel
        title={data.name || "Estadísticas"}
        eyebrow={`${data.className}${data.vip >= 1 ? " · VIP" : ""}`}
        aside={data.clan !== "Sin clan" ? <span className="text-wz-cream">{data.clan}</span> : "Sin clan"}
        keys={[["ESC", "Cerrar"]]}
        actions={<Button onClick={handleClose}>Cerrar</Button>}
        width={640}
      >
        <div className="grid grid-cols-4 gap-6 border-b border-wz-line px-7 py-5">
          <Figure label="Kills" value={data.kills.toLocaleString("es-AR")} />
          <Figure label="Muertes" value={data.deaths.toLocaleString("es-AR")} />
          <Figure label="K/D" value={data.kd} tone="amber" />
          <Figure label="Score" value={data.score.toLocaleString("es-AR")} />
        </div>
        <div className="wz-scroll grid max-h-[min(44vh,360px)] grid-cols-2 gap-x-10 px-7 py-4">
          {detail.map((section) => (
            <section key={section.title} className="mb-4 break-inside-avoid">
              <h2 className="mb-1 text-[12px] font-semibold text-wz-text-label">{section.title}</h2>
              <dl>
                {section.rows.map((row) => (
                  <div
                    key={`${section.title}-${row.label}`}
                    className="flex items-baseline justify-between gap-4 border-t border-wz-line py-2 text-[14px]"
                  >
                    <dt className="text-wz-text-muted">{row.label}</dt>
                    <dd className="truncate text-right tabular-nums text-wz-cream">{row.value}</dd>
                  </div>
                ))}
              </dl>
            </section>
          ))}
        </div>
      </Panel>
    </Overlay>
  );
}