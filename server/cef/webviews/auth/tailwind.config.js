/** @type {import('tailwindcss').Config} */
export default {
  content: ["./index.html", "./src/**/*.{js,ts,jsx,tsx}", "../shared/src/**/*.{js,ts,jsx,tsx}"],
  theme: {
    extend: {
      colors: {
        wz: {
          bg: "#0a0c0a",
          panel: "rgba(22, 28, 18, 0.96)",
          accent: { DEFAULT: "#556B2F", light: "#6B8E23", dark: "#3d4f22" },
          text: { DEFAULT: "#F5F5DC", muted: "#9a9a88", label: "#6b7358" },
          danger: "#c1452f",
        },
      },
      fontFamily: {
        wz: ['"Proxima Nova"', "system-ui", "sans-serif"],
        "wz-display": ['"Bebas Neue"', "sans-serif"],
        "wz-mono": ['"JetBrains Mono"', '"Consolas"', "ui-monospace", "monospace"],
      },
    },
  },
  plugins: [],
};
