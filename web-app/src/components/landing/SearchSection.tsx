"use client";

import { motion, useReducedMotion } from "motion/react";
import { PlayerSearchForm, type SearchState } from "./PlayerSearch";
import styles from "./SearchSection.module.css";

export function SearchSection({
  queryNick,
  onQueryConsumed,
  onSearchState,
}: {
  queryNick?: string | null;
  onQueryConsumed?: () => void;
  onSearchState: (state: SearchState) => void;
}) {
  const reduce = useReducedMotion();

  return (
    <section id="search" className={`section ${styles.section}`}>
      <div className="shell">
        <motion.div
          className={styles.inner}
          initial={reduce ? false : { opacity: 0, y: 16 }}
          whileInView={{ opacity: 1, y: 0 }}
          viewport={{ once: true, amount: 0.35 }}
          transition={{ duration: 0.45, ease: [0.16, 1, 0.3, 1] }}
        >
          <div className={styles.head}>
            <p className="sectionLabel">Players</p>
            <h2 className={styles.title}>Buscar jugador</h2>
            <p className={styles.sub}>Escribe un nick para ver stats, armas y calling card.</p>
          </div>
          <PlayerSearchForm
            queryNick={queryNick}
            onQueryConsumed={onQueryConsumed}
            onStateChange={onSearchState}
          />
        </motion.div>
      </div>
    </section>
  );
}
