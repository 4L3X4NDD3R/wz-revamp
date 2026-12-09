export const BRAND = {
  name: "Warzone",
  tagline: "TDM MILSIM",
  supportLine: "Descarga el launcher y entra al TDM milsim.",
  logo: "/brand/logo.png",
  background: "/brand/bg.jpg",
  discord: "https://discord.gg/wCVXTPS7",
  /** Direct .exe/.msi URL. Prefer GitHub Releases or same-VPS static file. */
  launcherDownloadUrl:
    process.env.NEXT_PUBLIC_LAUNCHER_DOWNLOAD_URL?.trim() || "",
  remoteLogo: "https://i.imgur.com/owshg3i.png",
  remoteBanner: "https://i.imgur.com/vVDKMkH.png",
} as const;
