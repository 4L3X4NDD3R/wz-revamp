import { useSyncExternalStore } from "react";
import { cefOn } from "@shared/cef";

export type HudVariant = 1 | 2 | 3;

export interface HudState {
  /** Server turned the WZ HUD on for this player (variant 0 = off). */
  enabled: boolean;
  variant: HudVariant;
  health: number;
  armor: number;
  money: number;
  weapon: number;
  ammo: number;
  /** Rounds loaded in the magazine (reported by the client), -1 = unknown: show the total only. */
  clip: number;
  /** The player's score (shown next to the money). */
  score: number;
  /** CRC32 (as a signed int) of the clan weapon variant's TXD whose icon replaces GTA's, 0 = none. */
  iconCrc: number;
  /** Vehicle weapon the player drives: 0 none, 1 Hunter (missile + minigun), 2 Rhino (cannon). */
  veh: 0 | 1 | 2 | 3;
  /** Health of the vehicle the player is in (-1 on foot) and the most it has shown (1000, 2500 for big ones). */
  vhp: number;
  vmax: number;
  /** Name of that vehicle (original or custom). */
  vname: string;
  /** Bombs the Rustler has left (-1: no counter). */
  bombs: number;
  /** Height the refused weapon needs, for the "too low" notice. */
  blockedMin: number;
  /** Height above the ground in metres (aircraft only; the Hunter needs 30 for missiles and minigun), -1 unknown. */
  alt: number;
  /** Aircraft the player flies: 0 none, 1 plane, 2 helicopter (the Hunter is one). */
  air: 0 | 1 | 2;
  /** Same, but only as the pilot (driver seat): shows the key hints (H flight marks, N bombs). */
  pilot: 0 | 1 | 2;
  /** Vertical speed in m/s (positive = climbing). */
  vs: number;
  /** When the last "hud:air" arrived: the tape moves on from there with the vertical speed. */
  altAt: number;
  /** Reload of the vehicle weapon: total ms and when it ends (Date.now() clock); demo: fixed progress. */
  reloadTotal: number;
  reloadEnd: number;
  reloadFix: number | null;
  /** Bomb just dropped: 1 single bomb (Rustler), 2 cluster burst (Nevada); its fall time and when it lands (Date.now()). */
  bombKind: 0 | 1 | 2;
  bombTotal: number;
  bombEnd: number;
  /** The player tried to fire a blocked vehicle weapon (Hunter too low): notice until this Date.now() time. */
  blockedUntil: number;
  /** Why: 1 too low, 2 still reloading. */
  blockedKind: 0 | 1 | 2 | 3;
  /** In-game clock. */
  hour: number;
  minute: number;
  /** km/h while driving, -1 on foot. */
  speed: number;
}

let state: HudState = {
  enabled: false,
  variant: 1,
  health: 100,
  armor: 0,
  money: 0,
  weapon: 0,
  ammo: 0,
  clip: -1,
  score: 0,
  iconCrc: 0,
  veh: 0,
  bombs: -1,
  vhp: -1,
  vmax: 1000,
  vname: "",
  blockedMin: 30,
  alt: -1,
  air: 0,
  pilot: 0,
  vs: 0,
  altAt: 0,
  reloadTotal: 0,
  reloadEnd: 0,
  reloadFix: null,
  bombKind: 0,
  bombTotal: 0,
  bombEnd: 0,
  blockedUntil: 0,
  blockedKind: 0,
  hour: 12,
  minute: 0,
  speed: -1,
};
const listeners = new Set<() => void>();

export function setHud(next: Partial<HudState>) {
  state = { ...state, ...next };
  listeners.forEach((l) => l());
}

export function useHud(): HudState {
  return useSyncExternalStore(
    (l) => {
      listeners.add(l);
      return () => listeners.delete(l);
    },
    () => state
  );
}

let bound = false;
/**
 * Server events (see modules/systems/ui/hud_cef.pwn):
 *   hud:enable  variant (0 = off, 1..3)
 *   hud:state   "health|armor|money|weapon|ammo|hour|minute|speed|clip|score|veh|air|icon|bombs|vhp|vmax|name"
 *   hud:reload  "total_ms|remaining_ms" (vehicle weapon fired) (one string: one event per change)
 *   hud:pilot   0 | 1 plane | 2 helicopter (driver seat only)
 *   hud:bomb    "kind|fall_ms" (1 bomb, 2 Nevada burst; ms until it lands)
 */
export function bindHudStore() {
  if (bound) return;
  bound = true;
  cefOn("hud:enable", (v: unknown) => {
    const n = Number(v) || 0;
    setHud({ enabled: n >= 1 && n <= 3, variant: (n >= 1 && n <= 3 ? n : 1) as HudVariant });
  });
  // A vehicle weapon was just fired (or the player got in while it still reloads): total and remaining ms.
  cefOn("hud:reload", (payload: unknown) => {
    const [total, remaining] = String(payload ?? "").split("|").map((x) => Number(x));
    if (!Number.isFinite(total) || !Number.isFinite(remaining)) return;
    console.log("[hud] reload " + total + " " + remaining);
    setHud({ reloadTotal: total, reloadEnd: Date.now() + Math.max(0, remaining), reloadFix: null });
  });
  // hud:blocked  "kind|ms|min height": a shot was refused (1 too low, 2 still reloading); show the notice for that long.
  cefOn("hud:blocked", (payload: unknown) => {
    const [kind, ms, min] = String(payload ?? "").split("|").map((x) => Number(x));
    setHud({
      blockedKind: (kind === 2 || kind === 3 ? kind : 1) as 1 | 2 | 3,
      blockedMin: Number.isFinite(min) && min > 0 ? min : 30,
      blockedUntil: Date.now() + (Number.isFinite(ms) && ms > 0 ? ms : 1500),
    });
  });
  // hud:bomb  "kind|fall_ms": a bomb left the aircraft and lands in fall_ms (bomb.pwn).
  cefOn("hud:bomb", (payload: unknown) => {
    const [kind, ms] = String(payload ?? "").split("|").map((x) => Number(x));
    const fall = Number.isFinite(ms) && ms > 0 ? ms : 0;
    setHud({ bombKind: (kind === 2 ? 2 : 1) as 1 | 2, bombTotal: fall, bombEnd: Date.now() + fall });
  });
  // hud:pilot  kind: 0 not piloting, 1 plane, 2 helicopter (warzone.asi draws the flight marks, H toggles them).
  cefOn("hud:pilot", (v: unknown) => {
    const n = Number(v);
    setHud({ pilot: (n === 1 || n === 2 ? n : 0) as 0 | 1 | 2 });
  });
  // hud:air  "height*10|vertical speed*10": tenths of a metre / of m/s, 20 times a second while flying.
  cefOn("hud:air", (payload: unknown) => {
    const [a10, v10] = String(payload ?? "").split("|").map((x) => Number(x));
    if (!Number.isFinite(a10) || !Number.isFinite(v10)) return;
    setHud({ alt: Math.max(0, a10 / 10), vs: v10 / 10, altAt: Date.now() });
  });
  cefOn("hud:state", (payload: unknown) => {
    const p = String(payload ?? "").split("|");
    if (p.length < 8) return;
    const [health, armor, money, weapon, ammo, hour, minute, speed, clip, score, veh, air, icon, bombs, vhp, vmax] = p.slice(0, 16).map((x) => Number(x));
    const vname = p.slice(16).join("|").trim();
    const flying = air === 1 || air === 2;
    setHud({
      health, armor, money, weapon, ammo, hour, minute, speed,
      clip: Number.isFinite(clip) ? clip : -1,
      score: Number.isFinite(score) ? score : 0,
      iconCrc: Number.isFinite(icon) ? icon : 0,
      veh: (veh === 1 || veh === 2 || veh === 3 ? veh : 0) as 0 | 1 | 2 | 3,
      bombs: Number.isFinite(bombs) ? bombs : -1,
      vhp: Number.isFinite(vhp) ? vhp : -1,
      vmax: Number.isFinite(vmax) && vmax > 0 ? vmax : 1000,
      vname,
      air: (flying ? air : 0) as 0 | 1 | 2,
      // The height and vertical speed come with "hud:air"; forget them once out of the aircraft.
      ...(flying ? {} : { alt: -1, vs: 0 }),
    });
  });
}
