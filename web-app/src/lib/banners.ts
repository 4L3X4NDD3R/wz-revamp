import { existsSync } from "node:fs";
import { readFile } from "node:fs/promises";
import path from "node:path";
import sharp from "sharp";

const BANNER_EXTS = ["gif", "png", "webp", "jpg", "jpeg"] as const;

export function resolveBannerPath(bannerKey: string): string | null {
  const safeKey = bannerKey.replace(/[^a-zA-Z0-9_-]/g, "");
  if (!safeKey) return null;

  const dir = path.join(process.cwd(), "public", "calling-cards", "banners");
  for (const ext of BANNER_EXTS) {
    const full = path.join(dir, `${safeKey}.${ext}`);
    if (existsSync(full)) return full;
  }
  const fallback = path.join(dir, "warzone.gif");
  return existsSync(fallback) ? fallback : null;
}

/** First frame of the equipped banner as PNG bytes for OG compositing. */
export async function loadBannerPng(bannerKey: string): Promise<Buffer | null> {
  const filePath = resolveBannerPath(bannerKey);
  if (!filePath) return null;

  try {
    return await sharp(filePath, { animated: false, pages: 1 }).png().toBuffer();
  } catch (err) {
    console.error("banner convert failed", bannerKey, err);
    try {
      return await readFile(filePath);
    } catch {
      return null;
    }
  }
}
