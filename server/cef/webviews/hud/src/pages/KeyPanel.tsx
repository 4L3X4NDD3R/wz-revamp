import type { HudState } from "../hudStore";
import { textShadow, u } from "./parts";

const CREAM = "#e6dfc8";
const AMBER = "#d6a34a";

/** One row: the key in a small box and what it does. */
function KeyRow({ k, label }: { k: string; label: string }) {
  return (
    <div style={{ display: "flex", alignItems: "center", gap: u(8) }}>
      <span
        style={{
          display: "inline-flex",
          alignItems: "center",
          justifyContent: "center",
          width: u(19),
          height: u(19),
          border: `${u(1)} solid ${AMBER}`,
          background: "rgba(14,14,12,0.55)",
          color: AMBER,
          fontSize: u(11),
          fontWeight: 700,
          flex: "none",
        }}
      >
        {k}
      </span>
      <span style={{ color: CREAM, fontSize: u(11), letterSpacing: u(2), textTransform: "uppercase", textShadow }}>{label}</span>
    </div>
  );
}

/** Pilot controls on the left edge: H shows / hides the flight marks, N drops a bomb (Rustler, Nevada). */
export default function KeyPanel({ s }: { s: HudState }) {
  if (s.pilot === 0) return null;
  const rows: [string, string][] = [["H", "Mira"]];
  if (s.veh === 3) rows.push(["N", "Lanzar bomba"]);
  return (
    <div style={{ position: "absolute", left: u(22), top: "50%", display: "flex", flexDirection: "column", gap: u(7) }}>
      {rows.map(([k, label]) => (
        <KeyRow key={k} k={k} label={label} />
      ))}
    </div>
  );
}
