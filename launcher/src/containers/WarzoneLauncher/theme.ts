// Palette taken from the OG Warzone logo: olive, cream and near-black.
// Status colors are tuned to sit on the dark olive background.
const ink = "#0f120d";
const ink2 = "#161a13";
const line = "#262c21";
const olive = "#3b4a2c";
const oliveHi = "#6f8452";
const cream = "#e6dfc8";
const creamDim = "#a9a593";
const muted = "#75776a";
const ok = "#8fae5f";
const amber = "#d6a34a";
const red = "#c0574a";

export const WZ = {
  ink,
  ink2,
  line,
  olive,
  oliveHi,
  cream,
  creamDim,
  muted,
  ok,
  amber,
  red,
  ctaHover: "#f1ebd6",
  ctaBusy: "#8e8a79",
  ctaFill: "#c9c0a3",

  // Legacy names still used by the players/mods panels.
  bg: ink,
  sidebar: ink2,
  panel: ink2,
  panelBorder: line,
  accent: olive,
  accentLight: oliveHi,
  accentDark: olive,
  text: cream,
  textMuted: creamDim,
  textLabel: muted,
  online: ok,
  offline: red,
  ping: amber,
  progressTrack: "#1d2219",
  heroText: cream,

  display: '"Bebas Neue", sans-serif',

  backgroundSlideshow: [
    "/warzone-bg-1.jpeg",
    "/warzone-bg-2.webp",
    "/warzone-bg-3.jpg",
  ],
  backgroundSlideMs: 7000,
};
