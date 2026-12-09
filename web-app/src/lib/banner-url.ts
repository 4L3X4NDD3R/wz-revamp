/** Public URL for an animated calling-card banner. */
export function getBannerPublicUrl(bannerKey: string, ext: "gif" | "png" | "webp" = "gif"): string {
  const safeKey = bannerKey.replace(/[^a-zA-Z0-9_-]/g, "") || "warzone";
  return `/calling-cards/banners/${safeKey}.${ext}`;
}
