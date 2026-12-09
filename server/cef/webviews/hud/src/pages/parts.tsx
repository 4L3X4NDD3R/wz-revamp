import { useState, type CSSProperties, type ReactNode } from "react";

/** Size in "1080p pixels": scales with the browser height so the HUD looks the same at any resolution. */
export const u = (n: number) => `calc(var(--hud-u) * ${n})`;

export function HudScale({ children }: { children: ReactNode }) {
  return (
    <div
      className="pointer-events-none fixed inset-0 select-none"
      style={{ ["--hud-u" as string]: "calc(100vh / 1080)" } as CSSProperties}
    >
      {children}
    </div>
  );
}

/** Health colour: olive when fine, amber under half, red under a quarter (no blinking). */
export function healthColor(hp: number): string {
  if (hp <= 25) return "#c0574a";
  if (hp <= 50) return "#d6a34a";
  return "#8fae5f";
}

export const ARMOR_COLOR = "#9fb4b8";

export function money(n: number): string {
  return `$${Math.max(0, Math.round(n)).toLocaleString("en-US")}`;
}

export function clock(h: number, m: number): string {
  return `${String(h).padStart(2, "0")}:${String(m).padStart(2, "0")}`;
}

export function clamp(v: number, lo = 0, hi = 100): number {
  return Math.min(hi, Math.max(lo, v));
}

export function HeartIcon({ size, color }: { size: number; color: string }) {
  return (
    <svg width={u(size)} height={u(size)} viewBox="0 0 24 24" fill={color} aria-hidden>
      <path d="M12 21s-7.5-4.6-9.6-9.2C.9 8.4 2.8 4.5 6.4 4.5c2 0 3.6 1.1 5.6 3.4 2-2.3 3.6-3.4 5.6-3.4 3.6 0 5.5 3.9 4 7.3C19.5 16.4 12 21 12 21z" />
    </svg>
  );
}

export function ShieldIcon({ size, color }: { size: number; color: string }) {
  return (
    <svg width={u(size)} height={u(size)} viewBox="0 0 24 24" fill={color} aria-hidden>
      <path d="M12 2 4 5v6c0 5 3.4 9.3 8 11 4.6-1.7 8-6 8-11V5l-8-3z" />
    </svg>
  );
}

export function BulletIcon({ size, color }: { size: number; color: string }) {
  return (
    <svg width={u(size)} height={u(size)} viewBox="0 0 24 24" fill={color} aria-hidden>
      <path d="M9 2h6l1 5v13a1 1 0 0 1-1 1H9a1 1 0 0 1-1-1V7l1-5z" />
    </svg>
  );
}

/**
 * Smooth bar: width follows the value; colour changes with `color`. With `fx`, adds a
 * "damage trail" (a pale layer that drains slowly behind the bar after a hit; healing
 * simply covers it), quarter ticks and a soft top highlight.
 */
export function Bar({ value, color, height, track = "rgba(15,18,13,0.72)", fx = false }: { value: number; color: string; height: number; track?: string; fx?: boolean }) {
  const pct = `${clamp(value)}%`;
  return (
    <div style={{ position: "relative", height: u(height), background: track, borderRadius: u(2), overflow: "hidden", boxShadow: "inset 0 0 0 1px rgba(230,223,200,0.12)" }}>
      {fx ? (
        <div
          className="hud-ghost"
          style={{
            position: "absolute",
            inset: 0,
            width: pct,
            background: "rgba(230,223,200,0.75)",
            transition: "width 750ms ease-out 380ms",
          }}
        />
      ) : null}
      <div
        className="hud-main"
        style={{
          position: "absolute",
          inset: 0,
          width: pct,
          background: fx ? `linear-gradient(180deg, rgba(255,255,255,0.28) 0%, rgba(255,255,255,0) 45%, rgba(0,0,0,0.18) 100%), ${color}` : color,
          backgroundColor: color,
          transition: "width 140ms ease-out, background-color 300ms ease",
        }}
      />
      {fx
        ? [25, 50, 75].map((p) => (
            <div key={p} style={{ position: "absolute", top: 0, bottom: 0, left: `${p}%`, width: u(1.5), background: "rgba(15,18,13,0.55)" }} />
          ))
        : null}
    </div>
  );
}

/** Bar split in blocks (retro military look). */
export function Segments({ value, color, count, height, gap = 3 }: { value: number; color: string; count: number; height: number; gap?: number }) {
  const lit = Math.ceil((clamp(value) / 100) * count);
  return (
    <div style={{ display: "flex", gap: u(gap) }}>
      {Array.from({ length: count }, (_, i) => (
        <div
          key={i}
          style={{
            flex: 1,
            height: u(height),
            background: i < lit ? color : "rgba(230,223,200,0.10)",
            transition: "background-color 200ms ease",
          }}
        />
      ))}
    </div>
  );
}

/** GTA's own weapon sprite (white on transparent, extracted by scripts/skins/extract_weapon_icons.py). */
export function WeaponIcon({ id, size, crc = 0 }: { id: number; size: number; crc?: number }) {
  // A clan variant with its own icon: weapons/custom/<CRC32 of its TXD>.png; GTA's by weapon id otherwise.
  const [customFailed, setCustomFailed] = useState(0);
  const hex = (crc >>> 0).toString(16).toUpperCase().padStart(8, "0");
  const custom = crc !== 0 && customFailed !== crc;
  return (
    <img
      key={custom ? hex : id}
      src={custom ? `./weapons/custom/${hex}.png` : `./weapons/${id}.png`}
      alt=""
      width={undefined}
      style={{ width: u(size), height: u(size), objectFit: "contain", filter: "drop-shadow(0 1px 1px rgba(0,0,0,0.85))" }}
      onError={(e) => {
        if (custom) {
          setCustomFailed(crc);
          return;
        }
        (e.currentTarget as HTMLImageElement).style.visibility = "hidden";
      }}
    />
  );
}

export const textShadow = "0 1px 0 rgba(0,0,0,0.9), 0 0 6px rgba(0,0,0,0.75)";
