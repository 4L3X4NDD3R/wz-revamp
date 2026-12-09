import type { HudState } from "../hudStore";
import { textShadow, u } from "./parts";

const NUM = { fontFamily: "Bebas Neue, Impact, sans-serif", lineHeight: 1 } as const;
const DANGER = "#c0574a";
const AMBER = "#d6a34a";
const CREAM = "#e6dfc8";
/** Rustler: bombs left (4 per /rb) and whether it is high enough to drop them (bomb.pwn: 50 m). */
export const BOMB_MAX = 4;
const BOMB_MIN_ALT = 50;

function BombIcon({ color }: { color: string }) {
  return (
    <svg width={u(34)} height={u(34)} viewBox="0 0 32 32" style={{ display: "block", flex: "none" }}>
      <path d="M16 3 L20 10 L12 10 Z" fill={color} />
      <rect x="13" y="9" width="6" height="14" fill={color} />
      <path d="M13 23 L19 23 L16 30 Z" fill={color} />
      <path d="M13 12 L7 15 L7 19 L13 17 Z M19 12 L25 15 L25 19 L19 17 Z" fill={color} opacity="0.75" />
    </svg>
  );
}

/** The strip above the health bar for the bomber: icon, label, segments (one per bomb) and the state on the right. */
export default function BombStrip({ s }: { s: HudState }) {
  const low = s.alt >= 0 && s.alt < BOMB_MIN_ALT;
  const empty = s.bombs <= 0;
  const blocked = low || empty;
  const color = blocked ? DANGER : AMBER;
  const status = empty ? "SIN BOMBAS" : low ? "BLOQUEADO" : `${s.bombs} / ${BOMB_MAX}`;
  const total = Math.max(BOMB_MAX, s.bombs);
  return (
    <div style={{ display: "flex", alignItems: "center", gap: u(16), marginBottom: u(12), textShadow }}>
      <BombIcon color={color} />
      <div style={{ flex: 1 }}>
        <div style={{ fontSize: u(13), letterSpacing: u(3), color: "#a9a593", marginBottom: u(5) }}>BOMBAS</div>
        <div style={{ display: "flex", gap: u(4) }}>
          {Array.from({ length: total }, (_, i) => (
            <div
              key={i}
              style={{
                flex: 1,
                height: u(9),
                background: i < s.bombs ? color : "rgba(230,223,200,0.14)",
                opacity: i < s.bombs ? (blocked ? 0.55 : 1) : 1,
                transition: "background 150ms ease",
              }}
            />
          ))}
        </div>
      </div>
      <span style={{ ...NUM, fontSize: u(36), letterSpacing: u(1), color: blocked ? DANGER : CREAM, whiteSpace: "nowrap" }}>{status}</span>
    </div>
  );
}
