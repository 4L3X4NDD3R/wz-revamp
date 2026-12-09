import { hasAmmo, weaponName } from "../weapons";
import type { HudState } from "../hudStore";
import { ARMOR_COLOR, Bar, HeartIcon, ShieldIcon, WeaponIcon, clock, healthColor, money, textShadow, u } from "./parts";

const NUM = { fontFamily: "Bebas Neue, Impact, sans-serif", lineHeight: 1 } as const;

/** Proposal 3 - "Cinta": the classic top-right spot, no background, right aligned rows. */
export default function HudC({ s }: { s: HudState }) {
  const hc = healthColor(s.health);
  const showAmmo = hasAmmo(s.weapon);
  const row = { display: "flex", alignItems: "center", justifyContent: "flex-end", gap: u(10) } as const;
  return (
    <div style={{ position: "absolute", top: u(34), right: u(40), width: u(300), color: "#e6dfc8", textShadow, textAlign: "right" }}>
      <div style={{ ...NUM, fontSize: u(46), letterSpacing: u(2) }}>{clock(s.hour, s.minute)}</div>
      <div style={{ ...NUM, fontSize: u(34), lineHeight: 1.1, color: "#d6a34a", marginTop: u(2) }}>{money(s.money)}</div>

      <div style={{ ...row, marginTop: u(16) }}>
        <div style={{ width: u(200) }}>
          <Bar value={s.health} color={hc} height={12} />
        </div>
        <HeartIcon size={20} color={hc} />
        <span style={{ ...NUM, fontSize: u(26), width: u(44) }}>{Math.round(s.health)}</span>
      </div>
      <div style={{ ...row, marginTop: u(8) }}>
        <div style={{ width: u(200) }}>
          <Bar value={s.armor} color={ARMOR_COLOR} height={8} />
        </div>
        <ShieldIcon size={20} color={ARMOR_COLOR} />
        <span style={{ ...NUM, fontSize: u(26), width: u(44) }}>{Math.round(s.armor)}</span>
      </div>

      <div style={{ display: "flex", justifyContent: "flex-end", marginTop: u(14) }}>
        <WeaponIcon id={s.weapon} crc={s.iconCrc} size={92} />
      </div>
      <div style={{ marginTop: u(-4), fontSize: u(17), letterSpacing: u(1.5), textTransform: "uppercase", opacity: 0.9 }}>{weaponName(s.weapon)}</div>
      {showAmmo ? <div style={{ ...NUM, fontSize: u(48) }}>{s.ammo}</div> : null}
    </div>
  );
}
