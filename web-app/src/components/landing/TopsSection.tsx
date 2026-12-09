"use client";

import { useEffect, useMemo, useState } from "react";
import { motion, useReducedMotion } from "motion/react";
import { formatKd, formatMoney, formatPlaytime } from "@/lib/format";
import type { TopCategory, TopsData } from "@/lib/types";
import styles from "./TopsSection.module.css";

const TABS: { id: TopCategory; label: string }[] = [
  { id: "kills", label: "Top Killers" },
  { id: "captures", label: "Top Capturadores" },
  { id: "score", label: "Top Score" },
  { id: "money", label: "Top Dinero" },
  { id: "playtime", label: "Top Tiempo" },
];

const EMPTY: TopsData = {
  kills: [],
  captures: [],
  score: [],
  money: [],
  playtime: [],
};

function formatValue(category: TopCategory, value: number, deaths?: number): string {
  if (category === "kills") {
    return `${value} - K/D ${formatKd(value, deaths ?? 0)}`;
  }
  if (category === "money") return formatMoney(value);
  if (category === "playtime") return formatPlaytime(value);
  return String(value);
}

export function TopsSection({
  initialData,
  onSelectNick,
}: {
  initialData?: TopsData;
  onSelectNick: (name: string) => void;
}) {
  const reduce = useReducedMotion();
  const [tab, setTab] = useState<TopCategory>("kills");
  const [data, setData] = useState<TopsData>(initialData ?? EMPTY);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    if (initialData) return;
    let cancelled = false;
    (async () => {
      try {
        const res = await fetch("/api/tops", { cache: "no-store" });
        if (!res.ok) throw new Error("failed");
        const json = (await res.json()) as TopsData;
        if (!cancelled) setData(json);
      } catch {
        if (!cancelled) setError("No se pudieron cargar los tops.");
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [initialData]);

  const rows = useMemo(() => data[tab] ?? [], [data, tab]);

  return (
    <section id="tops" className={`section ${styles.section}`}>
      <div className="shell">
        <motion.div
          initial={reduce ? false : { opacity: 0, y: 20 }}
          whileInView={{ opacity: 1, y: 0 }}
          viewport={{ once: true, amount: 0.2 }}
          transition={{ duration: 0.5, ease: [0.16, 1, 0.3, 1] }}
        >
          <div className="sectionHead">
            <p className="sectionLabel">Lifetime</p>
            <h2 className="sectionTitle">Tops del servidor</h2>
            <p className="sectionSub">
              Mismas categorias que /top in-game. Clickea un nick para abrir sus stats.
            </p>
          </div>

          <div className={styles.tabs} role="tablist">
            {TABS.map((item) => (
              <button
                key={item.id}
                type="button"
                role="tab"
                aria-selected={tab === item.id}
                className={tab === item.id ? styles.tabActive : styles.tab}
                onClick={() => setTab(item.id)}
              >
                {item.label}
              </button>
            ))}
          </div>

          {error ? <p className={styles.empty}>{error}</p> : null}

          <ol className={styles.list}>
            {rows.length === 0 && !error ? (
              <li className={styles.empty}>Sin datos.</li>
            ) : (
              rows.map((row, index) => (
                <motion.li
                  key={`${row.name}-${index}`}
                  className={styles.row}
                  initial={reduce ? false : { opacity: 0, y: 10 }}
                  whileInView={{ opacity: 1, y: 0 }}
                  viewport={{ once: true, amount: 0.2 }}
                  transition={{ delay: Math.min(index * 0.04, 0.35), duration: 0.35 }}
                >
                  <span className={styles.rank}>{index + 1}</span>
                  <button type="button" className={styles.name} onClick={() => onSelectNick(row.name)}>
                    {row.name}
                  </button>
                  <span className={styles.value}>{formatValue(tab, row.value, row.deaths)}</span>
                </motion.li>
              ))
            )}
          </ol>
        </motion.div>
      </div>
    </section>
  );
}
