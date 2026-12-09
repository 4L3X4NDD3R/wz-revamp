import path from "node:path";
import sharp from "sharp";
import { loadBannerPng } from "@/lib/banners";
import type { PlayerProfile } from "@/lib/player-stats";
import { formatKd } from "@/lib/format";

/** Wide short signature banner (classic forum style). */
export const OG_WIDTH = 700;
export const OG_HEIGHT = 110;

const ACCENT = "#b8a46a";
const LABEL = "#2f6fb3";
const VALUE = "#f06a3d";
const TEXT = "#1a1a1a";
const MUTED = "#555555";
const PANEL = "#e8e6e1";
const GRID = "#d0cdc6";

const BANNER_X = 250;
const BANNER_Y = 8;
const BANNER_W = 180;
const BANNER_H = 45;

function escapeXml(value: string): string {
  return value
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&apos;");
}

function shortWeaponName(name: string): string {
  return name.toUpperCase();
}

function buildCardSvg(profile: PlayerProfile): Buffer {
  const kd = formatKd(profile.kills, profile.deaths);
  const weapons = profile.weapons.slice(0, 6);

  const primaryStats = [
    { label: "Kills", value: String(profile.kills) },
    { label: "Deaths", value: String(profile.deaths) },
    { label: "Ratio", value: kd },
  ];

  const primarySvg = primaryStats
    .map((stat, i) => {
      const x = 250 + i * 90;
      return `
        <text x="${x}" y="68" fill="${LABEL}" font-size="10" font-family="Arial, sans-serif" font-weight="700">${escapeXml(stat.label)}</text>
        <text x="${x}" y="92" fill="${VALUE}" font-size="22" font-family="Arial Black, Arial, sans-serif" font-weight="900">${escapeXml(stat.value)}</text>
      `;
    })
    .join("");

  const weaponSvg =
    weapons.length === 0
      ? `<text x="530" y="40" fill="${MUTED}" font-size="10" font-family="Arial, sans-serif">No weapons</text>`
      : weapons
          .map((w, i) => {
            const y = 22 + i * 14;
            return `
              <text x="530" y="${y}" fill="${LABEL}" font-size="9" font-family="Arial, sans-serif" font-weight="700">${escapeXml(shortWeaponName(w.name))}</text>
              <text x="680" y="${y}" fill="${TEXT}" font-size="10" font-family="Arial Black, Arial, sans-serif" font-weight="900" text-anchor="end">${w.kills}</text>
            `;
          })
          .join("");

  const svg = `<?xml version="1.0" encoding="UTF-8"?>
<svg width="${OG_WIDTH}" height="${OG_HEIGHT}" viewBox="0 0 ${OG_WIDTH} ${OG_HEIGHT}" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <pattern id="mesh" width="8" height="8" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">
      <rect width="8" height="8" fill="${PANEL}" />
      <path d="M0 8 H8" stroke="${GRID}" stroke-width="1" />
    </pattern>
  </defs>

  <rect width="100%" height="100%" fill="url(#mesh)" />
  <rect x="0" y="0" width="236" height="100%" fill="rgba(255,255,255,0.38)" />
  <rect x="236" y="8" width="1" height="94" fill="${GRID}" />
  <rect x="520" y="8" width="1" height="94" fill="${GRID}" />

  <text x="12" y="16" fill="${MUTED}" font-size="9" font-family="Courier New, monospace">warzone.gg</text>
  <text x="12" y="40" fill="#1e4f8c" font-size="20" font-family="Arial Black, Arial, sans-serif" font-weight="900">WARZONE</text>
  <text x="122" y="38" fill="${ACCENT}" font-size="12" font-family="Georgia, serif" font-style="italic">TDM</text>

  <text x="12" y="72" fill="${TEXT}" font-size="18" font-family="Arial Black, Arial, sans-serif" font-weight="900">${escapeXml(profile.name)}</text>
  <text x="12" y="96" fill="${MUTED}" font-size="11" font-family="Arial, sans-serif">${escapeXml(profile.clanName ?? "Sin clan")}</text>

  <rect x="${BANNER_X}" y="${BANNER_Y}" width="${BANNER_W}" height="${BANNER_H}" fill="#111111" />

  ${primarySvg}
  ${weaponSvg}
</svg>`;

  return Buffer.from(svg);
}

export async function renderPlayerOgCard(profile: PlayerProfile): Promise<Buffer> {
  const bannerPng = await loadBannerPng(profile.equippedBanner);
  const overlay = buildCardSvg(profile);

  const base = sharp({
    create: {
      width: OG_WIDTH,
      height: OG_HEIGHT,
      channels: 3,
      background: { r: 232, g: 230, b: 225 },
    },
  });

  const layers: sharp.OverlayOptions[] = [{ input: overlay, top: 0, left: 0 }];

  if (bannerPng) {
    const strip = await sharp(bannerPng)
      .resize(BANNER_W, BANNER_H, { fit: "fill" })
      .png()
      .toBuffer();
    layers.push({ input: strip, top: BANNER_Y, left: BANNER_X });
  }

  try {
    const logoPath = path.join(process.cwd(), "public", "brand", "logo.png");
    const logo = await sharp(logoPath).resize(18, 18, { fit: "contain" }).png().toBuffer();
    layers.push({ input: logo, top: 24, left: 200 });
  } catch {
    // logo optional
  }

  return base.composite(layers).png({ compressionLevel: 9 }).toBuffer();
}
