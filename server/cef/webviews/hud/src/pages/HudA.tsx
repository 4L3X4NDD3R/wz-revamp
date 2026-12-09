import { hasAmmo, weaponName } from "../weapons";
import BombStrip from "./BombStrip";
import VehicleStrip from "./VehicleStrip";
import type { HudState } from "../hudStore";
import { ARMOR_COLOR, Bar, BulletIcon, HeartIcon, ShieldIcon, WeaponIcon, clock, healthColor, money, textShadow, u } from "./parts";

const NUM = { fontFamily: "Bebas Neue, Impact, sans-serif", lineHeight: 1 } as const;

/** Proposal 1 - "Barra": slim strip at the bottom centre, weapon and ammo above it. */
export default function HudA({ s }: { s: HudState }) {
  const hc = healthColor(s.health);
  const showAmmo = hasAmmo(s.weapon);
  return (
    <div style={{ position: "absolute", left: "50%", bottom: u(34), transform: "translateX(-50%)", width: u(640), color: "#e6dfc8" }}>
      {s.veh === 3 && s.bombs >= 0 ? <BombStrip s={s} /> : null}
      <div style={{ display: s.veh > 0 ? "none" : "flex", alignItems: "flex-end", justifyContent: "space-between", marginBottom: u(10), textShadow }}>
        <div style={{ display: "flex", alignItems: "center", gap: u(10) }}>
          <WeaponIcon id={s.weapon} crc={s.iconCrc} size={64} />
          <span style={{ fontWeight: 600, fontSize: u(20), letterSpacing: u(1), textTransform: "uppercase", opacity: 0.9 }}>{weaponName(s.weapon)}</span>
        </div>
        {showAmmo ? (
          <div style={{ display: "flex", alignItems: "baseline", gap: u(10) }}>
            <BulletIcon size={22} color="#d6a34a" />
            {s.clip >= 0 ? (
              <>
                <span style={{ ...NUM, fontSize: u(62), letterSpacing: u(1), color: s.clip <= 5 ? "#c0574a" : "#e6dfc8", transition: "color 200ms ease" }}>{s.clip}</span>
                <span style={{ ...NUM, fontSize: u(34), opacity: 0.7 }}>/ {Math.max(0, s.ammo - s.clip)}</span>
              </>
            ) : (
              <span style={{ ...NUM, fontSize: u(54), letterSpacing: u(1) }}>{s.ammo}</span>
            )}
          </div>
        ) : null}
      </div>
      <VehicleStrip s={s} />
      <div style={{ display: "flex", gap: u(14), alignItems: "center" }}>
        <div style={{ flex: 1 }}>
          <div style={{ display: "flex", alignItems: "center", gap: u(8), marginBottom: u(5), textShadow }}>
            <HeartIcon size={18} color={hc} />
            <span style={{ ...NUM, fontSize: u(28) }}>{Math.round(s.health)}</span>
          </div>
          <Bar value={s.health} color={hc} height={11} fx />
        </div>
        <div style={{ flex: 1 }}>
          <div style={{ display: "flex", alignItems: "center", gap: u(8), marginBottom: u(5), textShadow }}>
            <ShieldIcon size={18} color={ARMOR_COLOR} />
            <span style={{ ...NUM, fontSize: u(28) }}>{Math.round(s.armor)}</span>
          </div>
          <Bar value={s.armor} color={ARMOR_COLOR} height={11} fx />
        </div>
      </div>
      <div style={{ display: "flex", justifyContent: "space-between", marginTop: u(9), fontSize: u(17), opacity: 0.85, textShadow }}>
        <span style={{ display: "flex", alignItems: "baseline", gap: u(18) }}>
          <span style={{ color: "#d6a34a" }}>{money(s.money)}</span>
          <span>
            <span style={{ fontSize: u(13), letterSpacing: u(2), color: "#a9a593" }}>SCORE </span>
            {s.score.toLocaleString("en-US")}
          </span>
        </span>
        <span>{clock(s.hour, s.minute)}</span>
      </div>
    </div>
  );
}
