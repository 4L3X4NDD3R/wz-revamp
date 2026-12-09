import type { HudState } from "../hudStore";
import { textShadow, u } from "./parts";

const NUM = { fontFamily: "Bebas Neue, Impact, sans-serif", lineHeight: 1 } as const;

/**
 * GTA's own engine damage stages (open.mp "vehicle health" table), in absolute health points:
 * above 650 nothing, white smoke up to 650, grey up to 550, black up to 390, fire below 250.
 */
const STAGES = [
  { max: 250, label: "EN LLAMAS", color: "#c0574a" },
  { max: 390, label: "HUMO NEGRO", color: "#d2783f" },
  { max: 550, label: "HUMO GRIS", color: "#d6a34a" },
  { max: 650, label: "HUMO BLANCO", color: "#e6dfc8" },
];
const OK = "#8fae5f";

function stage(hp: number) {
  return STAGES.find((s) => hp < s.max) ?? null;
}

function CarIcon({ color }: { color: string }) {
  return (
    <svg width={u(34)} height={u(34)} viewBox="0 0 32 32" style={{ display: "block", flex: "none" }}>
      <path d="M4 20 L7 12 Q8 10 10 10 L22 10 Q24 10 25 12 L28 20 L28 24 L4 24 Z" fill="none" stroke={color} strokeWidth="2" strokeLinejoin="round" />
      <circle cx="10" cy="24" r="3" fill={color} />
      <circle cx="22" cy="24" r="3" fill={color} />
    </svg>
  );
}

/** Health of the vehicle the player is in: bar against the most it has shown, with GTA's smoke / fire marks. */
export default function VehicleStrip({ s }: { s: HudState }) {
  if (s.vhp < 0) return null;
  const hp = Math.max(0, s.vhp);
  const max = Math.max(1000, s.vmax);
  const st = stage(hp);
  const color = st ? st.color : OK;
  const pct = Math.min(100, (hp / max) * 100);
  return (
    <div style={{ display: "flex", alignItems: "center", gap: u(16), marginBottom: u(12), textShadow }}>
      <CarIcon color={color} />
      <div style={{ flex: 1 }}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", fontSize: u(13), letterSpacing: u(3), marginBottom: u(5), textTransform: "uppercase" }}>
          <span style={{ color: "#a9a593" }}>{s.vname || "Vehiculo"}</span>
          {st ? <span style={{ color, fontWeight: 600 }}>{st.label}</span> : null}
        </div>
        <div style={{ position: "relative", height: u(9), background: "rgba(230,223,200,0.14)" }}>
          <div style={{ height: "100%", width: `${pct}%`, background: color, transition: "width 150ms linear, background 250ms ease" }} />
          {STAGES.map((m) => (
            <div key={m.max} style={{ position: "absolute", top: 0, bottom: 0, left: `${(m.max / max) * 100}%`, width: 1, background: "rgba(15,18,13,0.85)" }} />
          ))}
        </div>
      </div>
      <span style={{ ...NUM, fontSize: u(36), letterSpacing: u(1), color: st ? color : "#e6dfc8", whiteSpace: "nowrap", minWidth: u(80), textAlign: "right" }}>
        {Math.round(hp)}
      </span>
    </div>
  );
}
