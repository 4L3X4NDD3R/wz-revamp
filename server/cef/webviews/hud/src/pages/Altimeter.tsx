import { useEffect, useState, type CSSProperties } from "react";
import type { HudState } from "../hudStore";
import { textShadow, u } from "./parts";

const NUM = { fontFamily: "Bebas Neue, Impact, sans-serif", lineHeight: 1 } as const;
const CREAM = "#e6dfc8";
const OK = "#8fae5f";
const AMBER = "#d6a34a";
const DANGER = "#c0574a";
/** Hunter: below this height above the ground its missiles and minigun are blocked (hunter.pwn). */
const HUNTER_MIN = 30;

/** Height colour: normal, amber close to the ground, red very close. */
function altColor(alt: number): string {
  if (alt < 6) return DANGER;
  if (alt < 15) return AMBER;
  return CREAM;
}

/** Vertical speed: red when falling fast, olive when climbing. */
function vsColor(vs: number): string {
  if (vs <= -8) return DANGER;
  if (vs >= 1) return OK;
  return CREAM;
}

function Telemetry({ s, align }: { s: HudState; align: CSSProperties["textAlign"] }) {
  const up = s.vs >= 0.5;
  const down = s.vs <= -0.5;
  return (
    <div style={{ textAlign: align, textShadow, color: CREAM }}>
      <div style={{ display: "flex", justifyContent: align === "right" ? "flex-end" : "flex-start", alignItems: "baseline", gap: u(8), color: vsColor(s.vs) }}>
        <span style={{ fontSize: u(20) }}>{up ? "▲" : down ? "▼" : "▬"}</span>
        <span style={{ ...NUM, fontSize: u(34) }}>{Math.abs(s.vs).toFixed(1)}</span>
        <span style={{ fontSize: u(15), opacity: 0.8 }}>m/s</span>
      </div>
      {s.speed >= 0 ? (
        <div style={{ display: "flex", justifyContent: align === "right" ? "flex-end" : "flex-start", alignItems: "baseline", gap: u(8), marginTop: u(4) }}>
          <span style={{ ...NUM, fontSize: u(34) }}>{Math.round(s.speed)}</span>
          <span style={{ fontSize: u(15), opacity: 0.8 }}>km/h</span>
        </div>
      ) : null}
    </div>
  );
}

/** Vertical tape on the right edge: a window of +-55 m around the current height, the exact height in a box and the vertical speed and speed under it. */
function Tape({ s }: { s: HudState }) {
  const H = 560; // tape height in 1080p pixels
  const K = 5; // pixels per metre
  const half = H / 2 / K;
  const alt = Math.max(0, s.alt);
  const first = Math.floor((alt - half) / 5) * 5;
  const ticks: number[] = [];
  for (let v = first; v <= alt + half + 5; v += 5) ticks.push(v);
  const y = (v: number) => H / 2 - (v - alt) * K;
  const color = altColor(alt);
  // Weapons that need height: Hunter 30 m, bombers 50 m.
  const minAlt = s.veh === 1 ? HUNTER_MIN : s.veh === 3 ? 50 : 0;
  const showMin = minAlt > 0;

  return (
    <div style={{ position: "absolute", right: u(54), top: "50%", transform: "translateY(-50%)", width: u(190), color: CREAM, textShadow }}>
      <div
        style={{
          position: "relative",
          height: u(H),
          WebkitMaskImage: "linear-gradient(180deg, transparent 0%, #000 14%, #000 86%, transparent 100%)",
          maskImage: "linear-gradient(180deg, transparent 0%, #000 14%, #000 86%, transparent 100%)",
        }}
      >
        {/* the tape line */}
        <div style={{ position: "absolute", right: u(60), top: 0, bottom: 0, width: u(2), background: "rgba(230,223,200,0.55)" }} />
        {/* ground: everything below 0 m */}
        {alt - half < 0 ? (
          <div
            style={{
              position: "absolute",
              right: u(60),
              width: u(70),
              top: u(y(0)),
              bottom: 0,
              background: "repeating-linear-gradient(135deg, rgba(15,18,13,0.75) 0 6px, rgba(192,87,74,0.55) 6px 9px)",
            }}
          />
        ) : null}
        {ticks
          .filter((v) => v >= 0)
          .map((v) => {
            const major = v % 10 === 0;
            return (
              <div key={v} style={{ position: "absolute", right: u(62), top: u(y(v)), transform: "translateY(-50%)", display: "flex", alignItems: "center", gap: u(8) }}>
                {major && !(showMin && v === minAlt) ? <span style={{ fontSize: u(15), opacity: 0.85 }}>{v}</span> : null}
                <span style={{ display: "block", width: u(major ? 22 : 12), height: u(2), background: "rgba(230,223,200,0.8)" }} />
              </div>
            );
          })}
        {showMin && alt - half < minAlt && alt + half > minAlt ? (
          <div style={{ position: "absolute", right: u(60), top: u(y(minAlt)), transform: "translateY(-50%)", display: "flex", alignItems: "center", gap: u(8) }}>
            <span style={{ fontSize: u(13), letterSpacing: u(1.5), color: AMBER }}>MIN {minAlt}</span>
            <span style={{ display: "block", width: u(40), height: u(3), background: AMBER }} />
          </div>
        ) : null}
      </div>
      {/* current height, always at the middle of the tape */}
      <div
        style={{
          position: "absolute",
          right: u(-4),
          top: "50%",
          transform: "translateY(-50%)",
          display: "flex",
          alignItems: "center",
        }}
      >
        <div style={{ width: 0, height: 0, borderTop: `${u(11)} solid transparent`, borderBottom: `${u(11)} solid transparent`, borderRight: `${u(14)} solid ${color}` }} />
        <div style={{ background: "rgba(15,18,13,0.88)", border: `1px solid ${color}`, padding: `${u(4)} ${u(12)}`, display: "flex", alignItems: "baseline", gap: u(3), minWidth: u(118), justifyContent: "flex-end" }}>
          <span style={{ ...NUM, fontSize: u(44), color, transition: "color 250ms ease" }}>{Math.floor(alt)}</span>
          <span style={{ ...NUM, fontSize: u(24), color, opacity: 0.8 }}>.{Math.floor((alt % 1) * 10)}</span>
          <span style={{ fontSize: u(16), color, marginLeft: u(3) }}>m</span>
        </div>
      </div>
      <div style={{ position: "absolute", right: u(4), top: `calc(100% + ${u(22)})` }}>
        <Telemetry s={s} align="right" />
      </div>
    </div>
  );
}

/** Altimeter for planes and helicopters: height above the ground, vertical speed and speed. */
export default function Altimeter({ s }: { s: HudState }) {
  const [, setTick] = useState(0);
  const flying = s.air !== 0 && s.alt >= 0;
  useEffect(() => {
    if (!flying) return;
    let raf = 0;
    const loop = () => {
      setTick((t) => t + 1);
      raf = window.requestAnimationFrame(loop);
    };
    raf = window.requestAnimationFrame(loop);
    return () => window.cancelAnimationFrame(raf);
  }, [flying]);
  if (!flying) return null;
  // Between server updates the height keeps moving with the last vertical speed (at most 0.5 s).
  const dt = s.altAt > 0 ? Math.min(0.5, Math.max(0, (Date.now() - s.altAt) / 1000)) : 0;
  return <Tape s={{ ...s, alt: Math.max(0, s.alt + s.vs * dt) }} />;
}
