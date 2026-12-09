import { useEffect, useState } from "react";
import type { HudState } from "../hudStore";
import { clamp, textShadow, u } from "./parts";

const NUM = { fontFamily: "Bebas Neue, Impact, sans-serif", lineHeight: 1 } as const;
const DANGER = "#c0574a";
const AMBER = "#d6a34a";
/** After the bomb lands, "IMPACTO" stays this long. */
const IMPACT_HOLD_MS = 700;

/** 0..1 progress of the reload; follows the server's total / end time, frozen for mockups. */
function useReloadProgress(s: HudState): number {
  const [, setTick] = useState(0);
  useEffect(() => {
    if (s.reloadFix !== null) return;
    let raf = 0;
    const loop = () => {
      setTick((t) => t + 1);
      raf = window.requestAnimationFrame(loop);
    };
    raf = window.requestAnimationFrame(loop);
    return () => window.cancelAnimationFrame(raf);
  }, [s.reloadFix]);
  if (s.reloadFix !== null) return clamp(s.reloadFix, 0, 1);
  if (s.reloadTotal <= 0) return 1;
  return clamp(1 - (s.reloadEnd - Date.now()) / s.reloadTotal, 0, 1);
}

/**
 * Centre notice for the Hunter and the Rhino: it only exists while the weapon reloads (a few
 * seconds) or when a shot was just refused for being too low; when the weapon is ready there
 * is nothing on screen. Sits a little under the crosshair so it never covers the target.
 * Bombers (Rustler, Nevada): "BOMBA LANZADA" counting down to the impact, then "IMPACTO".
 */
export default function ReloadBanner({ s }: { s: HudState }) {
  const progress = useReloadProgress(s);
  if (s.veh === 0) return null;

  const now = Date.now();
  const blocked = s.blockedUntil > now && (s.blockedKind !== 2 || progress < 1);
  const reloading = s.veh <= 2 && progress < 1;
  const falling = s.bombKind !== 0 && now < s.bombEnd + IMPACT_HOLD_MS;
  if (!blocked && !reloading && !falling) return null;
  if (!blocked && !reloading) return <BombNotice s={s} now={now} />;

  const weapon = s.veh === 1 ? "MISIL" : "CANON";
  const remaining = Math.max(0, (s.reloadTotal || (s.veh === 1 ? 3000 : 5000)) * (1 - progress)) / 1000;
  const color = DANGER;

  return (
    <div style={{ position: "absolute", left: "50%", top: "62%", transform: "translateX(-50%)", width: "max-content", minWidth: u(380), maxWidth: "90%", whiteSpace: "nowrap", textShadow }}>
      <div
        style={{
          background: "rgba(15,18,13,0.80)",
          border: `1px solid ${color}`,
          padding: `${u(10)} ${u(18)} ${u(12)}`,
          color: "#e6dfc8",
        }}
      >
        {blocked ? (
          <div style={{ display: "flex", justifyContent: "center", alignItems: "baseline", gap: u(12) }}>
            <span style={{ fontSize: u(22), letterSpacing: u(3), textTransform: "uppercase" }}>
              {s.blockedKind === 2 ? "Disparo anulado por recarga" : s.blockedKind === 3 ? "Sin bombas" : "Disparo anulado por altura"}
            </span>
            {s.blockedKind === 3 ? (
              <span style={{ ...NUM, fontSize: u(30), color }}>/RB PARA REABASTECER</span>
            ) : s.blockedKind === 2 ? (
              <span style={{ ...NUM, fontSize: u(30), color }}>
                {remaining.toFixed(1)}
                <span style={{ fontFamily: "Proxima Nova, sans-serif", fontSize: u(15), marginLeft: u(3) }}>s</span>
              </span>
            ) : (
              <span style={{ ...NUM, fontSize: u(30), color }}>SUBI A {s.blockedMin} M</span>
            )}
          </div>
        ) : (
          <div style={{ display: "flex", justifyContent: "center", alignItems: "baseline", gap: u(14) }}>
            <span style={{ fontSize: u(22), letterSpacing: u(3), textTransform: "uppercase" }}>Recargando {weapon.toLowerCase()}</span>
            <span style={{ ...NUM, fontSize: u(36), color }}>
              {remaining.toFixed(1)}
              <span style={{ fontFamily: "Proxima Nova, sans-serif", fontSize: u(17), marginLeft: u(4) }}>s</span>
            </span>
          </div>
        )}
        <div style={{ marginTop: u(9), height: u(5), background: "rgba(230,223,200,0.12)" }}>
          <div
            style={{
              height: "100%",
              width: blocked && s.blockedKind !== 2 ? "100%" : `${(1 - progress) * 100}%`,
              background: color,
              opacity: blocked && s.blockedKind !== 2 ? 0.5 : 1,
            }}
          />
        </div>
      </div>
    </div>
  );
}

/** A bomb is falling: fall time left and a bar that empties until it lands. */
function BombNotice({ s, now }: { s: HudState; now: number }) {
  const left = Math.max(0, s.bombEnd - now) / 1000;
  const landed = now >= s.bombEnd;
  const frac = s.bombTotal > 0 ? clamp((s.bombEnd - now) / s.bombTotal, 0, 1) : 0;
  return (
    <div style={{ position: "absolute", left: "50%", top: "62%", transform: "translateX(-50%)", width: "max-content", minWidth: u(380), maxWidth: "90%", whiteSpace: "nowrap", textShadow }}>
      <div style={{ background: "rgba(15,18,13,0.80)", border: `1px solid ${AMBER}`, padding: `${u(10)} ${u(18)} ${u(12)}`, color: "#e6dfc8" }}>
        <div style={{ display: "flex", justifyContent: "center", alignItems: "baseline", gap: u(14) }}>
          <span style={{ fontSize: u(22), letterSpacing: u(3), textTransform: "uppercase" }}>
            {s.bombKind === 2 ? "Ráfaga lanzada" : "Bomba lanzada"}
          </span>
          {landed ? (
            <span style={{ ...NUM, fontSize: u(36), color: AMBER }}>IMPACTO</span>
          ) : (
            <span style={{ ...NUM, fontSize: u(36), color: AMBER }}>
              <span style={{ fontFamily: "Proxima Nova, sans-serif", fontSize: u(15), marginRight: u(6), letterSpacing: u(2) }}>IMPACTO EN</span>
              {left.toFixed(1)}
              <span style={{ fontFamily: "Proxima Nova, sans-serif", fontSize: u(17), marginLeft: u(4) }}>s</span>
            </span>
          )}
        </div>
        <div style={{ marginTop: u(9), height: u(5), background: "rgba(230,223,200,0.12)" }}>
          <div style={{ height: "100%", width: `${frac * 100}%`, background: AMBER }} />
        </div>
      </div>
    </div>
  );
}
