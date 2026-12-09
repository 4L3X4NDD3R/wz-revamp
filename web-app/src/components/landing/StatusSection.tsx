"use client";

import { useEffect, useState } from "react";
import { motion, useReducedMotion } from "motion/react";
import type { ServerStatus as Status } from "@/lib/samp-query-types";
import styles from "./StatusSection.module.css";

const EMPTY: Status = {
  online: false,
  info: null,
  players: [],
  queriedAt: 0,
};

export function StatusSection({ onSelectNick }: { onSelectNick: (name: string) => void }) {
  const reduce = useReducedMotion();
  const [status, setStatus] = useState<Status>(EMPTY);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    let cancelled = false;

    async function load() {
      try {
        const res = await fetch("/api/server", { cache: "no-store" });
        if (!res.ok) throw new Error("bad status");
        const data = (await res.json()) as Status;
        if (!cancelled) setStatus(data);
      } catch {
        if (!cancelled) setStatus(EMPTY);
      } finally {
        if (!cancelled) setLoading(false);
      }
    }

    load();
    const id = setInterval(load, 15_000);
    return () => {
      cancelled = true;
      clearInterval(id);
    };
  }, []);

  const players = status.info?.players ?? 0;
  const maxPlayers = status.info?.maxPlayers ?? 0;
  const sortedPlayers = [...status.players].sort((a, b) => b.score - a.score);

  return (
    <section id="status" className={`section ${styles.section}`}>
      <div className="shell">
        <motion.div
          initial={reduce ? false : { opacity: 0, y: 20 }}
          whileInView={{ opacity: 1, y: 0 }}
          viewport={{ once: true, amount: 0.25 }}
          transition={{ duration: 0.5, ease: [0.16, 1, 0.3, 1] }}
        >
          <div className="sectionHead">
            <p className="sectionLabel">Live</p>
            <h2 className="sectionTitle">Estado del servidor</h2>
            <p className="sectionSub">
              Jugadores online via query open.mp. Clickea un nick para ver sus stats.
            </p>
          </div>

          <div className={styles.split}>
            <div className={styles.meta}>
              <div className={`${styles.badge} ${status.online ? styles.online : styles.offline}`}>
                {loading ? "..." : status.online ? "Online" : "Offline"}
              </div>
              <h3 className={styles.hostname}>{status.info?.hostname || "Warzone"}</h3>
              <p className={styles.gamemode}>
                {status.info?.gamemode || "T:DM MILSIM"}
                {status.info?.language ? ` - ${status.info.language}` : ""}
              </p>
              <div className={styles.metrics}>
                <div>
                  <span>Players</span>
                  <strong>{status.online ? `${players}/${maxPlayers}` : "--"}</strong>
                </div>
                <div>
                  <span>Password</span>
                  <strong>{status.info ? (status.info.password ? "Yes" : "No") : "--"}</strong>
                </div>
              </div>
            </div>

            <div className={styles.listWrap}>
              <h3 className={styles.listTitle}>Active players</h3>
              {!status.online ? (
                <p className={styles.empty}>Server unreachable.</p>
              ) : sortedPlayers.length === 0 ? (
                <p className={styles.empty}>No players online.</p>
              ) : (
                <ul className={styles.list}>
                  {sortedPlayers.map((player, i) => (
                    <motion.li
                      key={player.name}
                      className={styles.row}
                      initial={reduce ? false : { opacity: 0, y: 8 }}
                      whileInView={{ opacity: 1, y: 0 }}
                      viewport={{ once: true, amount: 0.2 }}
                      transition={{ delay: Math.min(i * 0.03, 0.3), duration: 0.35 }}
                    >
                      <button type="button" onClick={() => onSelectNick(player.name)}>
                        {player.name}
                      </button>
                      <span>{player.score}</span>
                    </motion.li>
                  ))}
                </ul>
              )}
            </div>
          </div>
        </motion.div>
      </div>
    </section>
  );
}
