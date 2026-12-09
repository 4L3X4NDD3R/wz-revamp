import { hasAmmo, weaponName } from "../weapons";
import type { HudState } from "../hudStore";
import { ARMOR_COLOR, Segments, WeaponIcon, clock, healthColor, money, u } from "./parts";

const NUM = { fontFamily: "Bebas Neue, Impact, sans-serif", lineHeight: 1 } as const;

/** Proposal 2 - "Placa": a dark card at the bottom right, segmented bars and a big ammo counter. */
export default function HudB({ s }: { s: HudState }) {
  const hc = healthColor(s.health);
  const showAmmo = hasAmmo(s.weapon);
  return (
    <div
      style={{
        position: "absolute",
        right: u(36),
        bottom: u(36),
        width: u(330),
        padding: `${u(16)} ${u(18)} ${u(14)}`,
        background: "rgba(15,18,13,0.84)",
        border: "1px solid #262c21",
        borderLeft: `${u(4)} solid #6f8452`,
        color: "#e6dfc8",
      }}
    >
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
        <div>
          <WeaponIcon id={s.weapon} crc={s.iconCrc} size={84} />
          <div style={{ fontSize: u(15), letterSpacing: u(1.5), textTransform: "uppercase", color: "#a9a593", marginTop: u(-4) }}>{weaponName(s.weapon)}</div>
        </div>
        {showAmmo ? <span style={{ ...NUM, fontSize: u(70), lineHeight: 0.9 }}>{s.ammo}</span> : null}
      </div>

      <div style={{ marginTop: u(14) }}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", marginBottom: u(4) }}>
          <span style={{ fontSize: u(13), letterSpacing: u(2), color: "#75776a" }}>VIDA</span>
          <span style={{ ...NUM, fontSize: u(30), color: hc }}>{Math.round(s.health)}</span>
        </div>
        <Segments value={s.health} color={hc} count={20} height={10} />
      </div>
      <div style={{ marginTop: u(10) }}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", marginBottom: u(4) }}>
          <span style={{ fontSize: u(13), letterSpacing: u(2), color: "#75776a" }}>CHALECO</span>
          <span style={{ ...NUM, fontSize: u(30), color: ARMOR_COLOR }}>{Math.round(s.armor)}</span>
        </div>
        <Segments value={s.armor} color={ARMOR_COLOR} count={20} height={6} />
      </div>

      <div style={{ display: "flex", justifyContent: "space-between", marginTop: u(14), paddingTop: u(10), borderTop: "1px solid #262c21", fontSize: u(16) }}>
        <span style={{ color: "#d6a34a" }}>{money(s.money)}</span>
        <span style={{ color: "#a9a593" }}>{clock(s.hour, s.minute)}</span>
      </div>
    </div>
  );
}
