import { useEffect, useMemo, useRef, useState } from "react";
import { Button, FocusTrap, Overlay, Panel, Tabs } from "@shared/ui";
import { useCef } from "@shared/CefProvider";

type TopTab = "kills" | "captures" | "score" | "money" | "playtime";

interface TopRow {
  name: string;
  value: number;
  deaths?: number;
}

interface TopsData {
  kills: TopRow[];
  captures: TopRow[];
  score: TopRow[];
  money: TopRow[];
  playtime: TopRow[];
}

const TABS: { id: TopTab; label: string }[] = [
  { id: "kills", label: "Kills" },
  { id: "captures", label: "Capturas" },
  { id: "score", label: "Score" },
  { id: "money", label: "Dinero" },
  { id: "playtime", label: "Tiempo jugado" },
];

function parseSection(raw: string, withDeaths: boolean): TopRow[] {
  if (!raw) return [];
  const rows: TopRow[] = [];
  for (const entry of raw.split(";")) {
    if (!entry) continue;
    const parts = entry.split("|");
    const name = parts[0]?.trim();
    if (!name) continue;
    const value = Number.parseInt(parts[1] ?? "0", 10);
    if (!Number.isFinite(value)) continue;
    if (withDeaths) {
      const deaths = Number.parseInt(parts[2] ?? "0", 10);
      rows.push({
        name,
        value,
        deaths: Number.isFinite(deaths) ? deaths : 0,
      });
    } else {
      rows.push({ name, value });
    }
  }
  return rows;
}

function parseTopsPayload(raw: string): TopsData {
  const empty: TopsData = {
    kills: [],
    captures: [],
    score: [],
    money: [],
    playtime: [],
  };
  if (!raw) return empty;

  const sections = raw.split("#");
  for (const section of sections) {
    if (!section) continue;
    const kind = section[0];
    const body = section.slice(1);
    if (kind === "K") empty.kills = parseSection(body, true);
    else if (kind === "C") empty.captures = parseSection(body, false);
    else if (kind === "S") empty.score = parseSection(body, false);
    else if (kind === "M") empty.money = parseSection(body, false);
    else if (kind === "P") empty.playtime = parseSection(body, false);
  }
  return empty;
}

function formatKd(kills: number, deaths: number): string {
  const d = Math.max(deaths, 1);
  return (kills / d).toFixed(2);
}

function formatMoney(value: number): string {
  return `$${value.toLocaleString("en-US")}`;
}

function formatPlaytimeHours(seconds: number): string {
  return `${(seconds / 3600).toFixed(1)} h`;
}

export default function TopsPanel({
  initialPayload = null,
}: {
  initialPayload?: string | null;
}) {
  const { emit, on, off, isReady } = useCef();
  const [visible, setVisible] = useState(initialPayload != null);
  const [tab, setTab] = useState<TopTab>("kills");
  const [data, setData] = useState<TopsData>(() =>
    parseTopsPayload(initialPayload ?? "")
  );
  const focusTrapRef = useRef<HTMLInputElement>(null);

  const focusTrap = () => {
    focusTrapRef.current?.focus({ preventScroll: true });
  };

  const handleClose = () => {
    emit("tops:close");
    setVisible(false);
  };

  useEffect(() => {
    if (initialPayload == null) return;
    setData(parseTopsPayload(initialPayload));
    setVisible(true);
  }, [initialPayload]);

  useEffect(() => {
    if (!isReady) return;

    const onInit = (payload: unknown) => {
      setData(parseTopsPayload(String(payload ?? "")));
      setVisible(true);
    };
    const onClose = () => setVisible(false);

    on("tops:init", onInit);
    on("tops:close", onClose);

    // Paint the mounted view before asking Pawn to ShowBrowser.
    let cancelled = false;
    requestAnimationFrame(() => {
      requestAnimationFrame(() => {
        if (!cancelled) emit("tops:ready");
      });
    });

    return () => {
      cancelled = true;
      off("tops:init", onInit);
      off("tops:close", onClose);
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

    // CEF FocusBrowser eats game keys — close must happen here (same as backpack).
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape" || e.key === "n" || e.key === "N") {
        e.preventDefault();
        e.stopPropagation();
        emit("tops:close");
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

  const rows = useMemo(() => {
    if (tab === "kills") return data.kills;
    if (tab === "captures") return data.captures;
    if (tab === "score") return data.score;
    if (tab === "playtime") return data.playtime;
    return data.money;
  }, [tab, data]);

  if (!visible) return null;

  const valueOf = (row: TopRow): string => {
    if (tab === "money") return formatMoney(row.value);
    if (tab === "playtime") return formatPlaytimeHours(row.value);
    return row.value.toLocaleString("es-AR");
  };
  const valueHead: Record<TopTab, string> = {
    kills: "Kills",
    captures: "Capturas",
    score: "Score",
    money: "Dinero",
    playtime: "Tiempo",
  };
  const shown = rows.filter((r) => r.value > 0);

  return (
    <Overlay>
      <FocusTrap inputRef={focusTrapRef} />
      <Panel title="Rankings" eyebrow="Histórico" keys={[["ESC", "Cerrar"]]} actions={<Button onClick={handleClose}>Cerrar</Button>} width={680}>
        <Tabs tabs={TABS} active={tab} onSelect={setTab} />
        <div className="wz-scroll max-h-[min(54vh,440px)] px-7 pb-4">
          {shown.length === 0 ? (
            <p className="py-12 text-center text-[15px] text-wz-text-muted">
              Temporada nueva: todavía no hay datos en este ranking.
            </p>
          ) : (
            <table className="w-full border-collapse text-[15px]">
              <thead>
                <tr className="text-left text-[12px] text-wz-text-label">
                  <th className="w-10 py-3 font-semibold">#</th>
                  <th className="py-3 font-semibold">Jugador</th>
                  <th className="py-3 text-right font-semibold">{valueHead[tab]}</th>
                  {tab === "kills" ? (
                    <>
                      <th className="py-3 text-right font-semibold">Muertes</th>
                      <th className="py-3 text-right font-semibold">K/D</th>
                    </>
                  ) : null}
                </tr>
              </thead>
              <tbody>
                {shown.map((row, index) => (
                  <tr key={`${tab}-${row.name}-${index}`} className="border-t border-wz-line">
                    <td
                      className="py-2.5 tabular-nums"
                      style={{ color: index < 3 ? "#d6a34a" : "#75776a" }}
                    >
                      {index + 1}
                    </td>
                    <td className="py-2.5 text-wz-cream">{row.name}</td>
                    <td className="py-2.5 text-right tabular-nums text-wz-cream">{valueOf(row)}</td>
                    {tab === "kills" ? (
                      <>
                        <td className="py-2.5 text-right tabular-nums text-wz-text-muted">
                          {(row.deaths ?? 0).toLocaleString("es-AR")}
                        </td>
                        <td className="py-2.5 text-right tabular-nums text-wz-text-muted">
                          {formatKd(row.value, row.deaths ?? 0)}
                        </td>
                      </>
                    ) : null}
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </div>
      </Panel>
    </Overlay>
  );
}