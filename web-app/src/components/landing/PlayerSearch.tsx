"use client";

import { FormEvent, useEffect, useId, useState } from "react";
import { motion, useReducedMotion } from "motion/react";
import type { PlayerProfile } from "@/lib/player-stats";
import { formatKd, formatMoney, formatPlaytime } from "@/lib/format";
import { CallingCardBanner } from "./CallingCardBanner";
import styles from "./PlayerSearch.module.css";

type SearchState =
  | { status: "idle" }
  | { status: "loading" }
  | { status: "empty" }
  | { status: "error"; message: string }
  | { status: "ready"; profile: PlayerProfile };

async function fetchPlayer(value: string): Promise<SearchState> {
  const nick = value.trim();
  if (!nick) return { status: "idle" };
  try {
    const res = await fetch(`/api/player/${encodeURIComponent(nick)}`, {
      cache: "no-store",
    });
    if (res.status === 404) return { status: "empty" };
    if (!res.ok) return { status: "error", message: "No se pudo consultar la base de datos." };
    const profile = (await res.json()) as PlayerProfile;
    return { status: "ready", profile };
  } catch {
    return { status: "error", message: "Error de red al buscar jugador." };
  }
}

export function PlayerSearchForm({
  queryNick,
  onQueryConsumed,
  onStateChange,
}: {
  queryNick?: string | null;
  onQueryConsumed?: () => void;
  onStateChange: (state: SearchState) => void;
}) {
  const inputId = useId();
  const [nick, setNick] = useState("");
  const [loading, setLoading] = useState(false);

  async function runSearch(raw: string) {
    const value = raw.trim();
    setNick(value);
    if (!value) {
      onStateChange({ status: "idle" });
      return;
    }
    setLoading(true);
    onStateChange({ status: "loading" });
    const next = await fetchPlayer(value);
    onStateChange(next);
    setLoading(false);
    if (next.status === "ready" || next.status === "empty" || next.status === "error") {
      document.getElementById("result")?.scrollIntoView({ behavior: "smooth", block: "start" });
    }
  }

  useEffect(() => {
    if (!queryNick) return;
    void runSearch(queryNick);
    onQueryConsumed?.();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [queryNick]);

  function onSubmit(e: FormEvent) {
    e.preventDefault();
    void runSearch(nick);
  }

  return (
    <div className={styles.wrap}>
      <form className={styles.form} onSubmit={onSubmit}>
        <label htmlFor={inputId} className={styles.label}>
          Nickname
        </label>
        <div className={styles.row}>
          <input
            id={inputId}
            name="nick"
            value={nick}
            onChange={(e) => setNick(e.target.value)}
            maxLength={24}
            placeholder="Ej: omaretot"
            autoComplete="off"
            spellCheck={false}
            className={styles.input}
          />
          <button type="submit" className={styles.button} disabled={loading}>
            {loading ? "Buscando..." : "Buscar"}
          </button>
        </div>
      </form>
    </div>
  );
}

export function PlayerSearchResult({ state }: { state: SearchState }) {
  const reduce = useReducedMotion();

  if (state.status === "idle") return null;

  return (
    <section id="result" className={styles.resultSection}>
      <div className="shell">
        {state.status === "loading" ? (
          <div className={styles.skeleton} aria-busy="true">
            <div className={styles.skelBlock} />
            <div className={styles.skelGrid}>
              {Array.from({ length: 6 }).map((_, i) => (
                <div key={i} className={styles.skelStat} />
              ))}
            </div>
          </div>
        ) : null}

        {state.status === "empty" ? (
          <p className={styles.message}>Jugador no encontrado.</p>
        ) : null}

        {state.status === "error" ? (
          <p className={styles.message}>{state.message}</p>
        ) : null}

        {state.status === "ready" ? (
          <motion.div
            className={styles.panel}
            initial={reduce ? false : { opacity: 0, y: 16 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ duration: 0.45, ease: [0.16, 1, 0.3, 1] }}
          >
            <div className={styles.panelHead}>
              <div>
                <p className={styles.eyebrow}>Player card</p>
                <h2 className={styles.name}>{state.profile.name}</h2>
                <p className={styles.clan}>{state.profile.clanName ?? "Sin clan"}</p>
              </div>
              <a
                className={styles.share}
                href={`/player/${encodeURIComponent(state.profile.name)}`}
                target="_blank"
                rel="noreferrer"
              >
                Compartir
              </a>
            </div>

            <CallingCardBanner
              bannerKey={state.profile.equippedBanner}
              alt={`${state.profile.name} calling card`}
            />

            <div className={styles.preview}>
              <p className={styles.previewLabel}>Share card (static)</p>
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src={`/api/og/${encodeURIComponent(state.profile.name)}`}
                alt={`${state.profile.name} OG card`}
                width={700}
                height={110}
              />
            </div>

            <div className={styles.grid}>
              <Stat label="Kills" value={String(state.profile.kills)} />
              <Stat label="Deaths" value={String(state.profile.deaths)} />
              <Stat label="K/D" value={formatKd(state.profile.kills, state.profile.deaths)} />
              <Stat label="Captures" value={String(state.profile.captures)} />
              <Stat label="Score" value={String(state.profile.score)} />
              <Stat label="Money" value={formatMoney(state.profile.money)} />
              <Stat label="Playtime" value={formatPlaytime(state.profile.playtime)} />
              <Stat label="Banner" value={state.profile.equippedBanner} />
            </div>

            <div className={styles.weapons}>
              <h3>Weapons</h3>
              {state.profile.weapons.length === 0 ? (
                <p className={styles.message}>No weapon kills recorded.</p>
              ) : (
                <ul>
                  {state.profile.weapons.map((w) => (
                    <li key={w.weapon}>
                      <span>{w.name}</span>
                      <strong>{w.kills}</strong>
                    </li>
                  ))}
                </ul>
              )}
            </div>
          </motion.div>
        ) : null}
      </div>
    </section>
  );
}

export type { SearchState };

function Stat({ label, value }: { label: string; value: string }) {
  return (
    <div className={styles.stat}>
      <span>{label}</span>
      <strong>{value}</strong>
    </div>
  );
}
