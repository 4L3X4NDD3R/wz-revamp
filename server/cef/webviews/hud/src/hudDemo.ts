// Dev preview only (?demo=hud&variant=1..3): fake server values that move around.
import { setHud, type HudVariant } from "./hudStore";

let started = false;

export function startHudDemo(variant: HudVariant) {
  if (started) return;
  started = true;
  const fixed = new URLSearchParams(window.location.search).get("fixed");
  setHud({
    enabled: true,
    variant,
    health: 86,
    armor: 42,
    money: 1250350,
    weapon: 31,
    ammo: 186,
    clip: 24,
    score: 3923,
    hour: 17,
    minute: 39,
    speed: -1,
  });
  // ?veh=1|2&reload=0.55&alt=48: Hunter / Rhino reload bar frozen at a fraction (mockups).
  const q = new URLSearchParams(window.location.search);
  const veh = Number(q.get("veh")) || 0;
  if (veh === 1 || veh === 2) {
    setHud({
      veh: veh as 1 | 2,
      alt: q.get("alt") !== null ? Number(q.get("alt")) : veh === 1 ? 48 : -1,
      reloadTotal: veh === 1 ? 3000 : 5000,
      reloadFix: q.get("reload") !== null ? Number(q.get("reload")) : 1,
    });
  }
  // ?vhp=700&vmax=1000: vehicle health bar.
  if (q.get("vhp") !== null) setHud({ vhp: Number(q.get("vhp")), vmax: Number(q.get("vmax") ?? 1000), vname: q.get("vname") ?? "Sultan" });
  // ?veh=3&bombs=3&alt=48: Rustler bomb strip.
  if (veh === 3) setHud({ veh: 3, bombs: Number(q.get("bombs") ?? 3), alt: Number(q.get("alt") ?? 80), air: 1, pilot: 1 });
  // ?bomb=3100: "BOMBA LANZADA" landing in that many ms (?burst=1 for the Nevada).
  if (q.get("bomb") !== null) {
    const ms = Number(q.get("bomb"));
    setHud({ bombKind: q.get("burst") ? 2 : 1, bombTotal: ms, bombEnd: Date.now() + ms });
  }
  // ?pilot=1|2: key hints on the left (H flight marks; N bombs with veh=3).
  if (q.get("pilot") !== null) setHud({ pilot: (Number(q.get("pilot")) === 2 ? 2 : 1) as 1 | 2 });
  if (q.get("blocked")) setHud({ blockedUntil: Date.now() + 3_600_000 });
  // ?air=1|2&alt=48&vs=3.2&speed=180: altimeter mockups.
  const air = Number(q.get("air")) || 0;
  if (air === 1 || air === 2) {
    setHud({
      air: air as 1 | 2,
      alt: Number(q.get("alt") ?? 48),
      vs: Number(q.get("vs") ?? 0),
      speed: Number(q.get("speed") ?? 180),
    });
  }
  // ?hit=1: take a hit right after loading, to see the damage trail in a screenshot.
  if (new URLSearchParams(window.location.search).get("hit")) {
    // The trail drains over 60 s here so a screenshot catches it.
    const style = document.createElement("style");
    style.textContent = ".hud-ghost{transition-duration:60s !important;transition-delay:0s !important}.hud-main{transition:none !important}";
    document.head.appendChild(style);
    window.setTimeout(() => setHud({ health: 52 }), 150);
  }
  if (fixed) return; // screenshots: keep the values still
  let t = 0;
  window.setInterval(() => {
    t++;
    setHud({
      health: Math.max(8, Math.round(60 + 40 * Math.sin(t / 8))),
      armor: Math.max(0, Math.round(45 + 45 * Math.sin(t / 11))),
      ammo: Math.max(0, 186 - (t % 120)),
      clip: 30 - (t % 30),
      minute: (39 + Math.floor(t / 10)) % 60,
    });
  }, 400);
}
