/** @type {import('tailwindcss').Config} */
// Palette shared with the launcher (launcher/src/containers/WarzoneLauncher/theme.ts)
// and the website (web/public/assets/site.css): olive, cream and near-black from the logo.
export default {
  content: [
    "./index.html",
    "./src/**/*.{js,ts,jsx,tsx}",
    "../shared/src/**/*.{js,ts,jsx,tsx}",
    "../auth/src/**/*.{js,ts,jsx,tsx}",
    "../backpack/src/**/*.{js,ts,jsx,tsx}",
    "../class/src/**/*.{js,ts,jsx,tsx}",
    "../tops/src/**/*.{js,ts,jsx,tsx}",
    "../stats/src/**/*.{js,ts,jsx,tsx}",
    "../callingcard/src/**/*.{js,ts,jsx,tsx}",
    "../season/src/**/*.{js,ts,jsx,tsx}",
    "../perks/src/**/*.{js,ts,jsx,tsx}",
    "../chat/src/**/*.{js,ts,jsx,tsx}",
    "../hud/src/**/*.{js,ts,jsx,tsx}",
  ],
  theme: {
    extend: {
      colors: {
        wz: {
          ink: "#0f120d",
          ink2: "#161a13",
          ink3: "#1d2219",
          line: "#262c21",
          cream: "#e6dfc8",
          ok: "#8fae5f",
          amber: "#d6a34a",
          // Legacy names kept so older markup keeps rendering with the new palette.
          bg: "#0f120d",
          panel: "rgba(15, 18, 13, 0.96)",
          accent: { DEFAULT: "#3b4a2c", light: "#6f8452", dark: "#2c3721" },
          text: { DEFAULT: "#e6dfc8", muted: "#a9a593", label: "#75776a" },
          danger: "#c0574a",
        },
      },
      fontFamily: {
        wz: ['"Proxima Nova"', "system-ui", "sans-serif"],
        "wz-display": ['"Bebas Neue"', "Impact", "sans-serif"],
        "wz-mono": ['"JetBrains Mono"', '"Consolas"', "ui-monospace", "monospace"],
      },
    },
  },
  plugins: [],
};
