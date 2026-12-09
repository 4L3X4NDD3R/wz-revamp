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
      keyframes: {
        "wz-slide-up": {
          from: { opacity: "0", transform: "translateY(12px) scale(0.97)" },
          to:   { opacity: "1", transform: "translateY(0) scale(1)" },
        },
        "wz-slide-up-banner": {
          from: { opacity: "0", transform: "translateY(16px)" },
          to:   { opacity: "1", transform: "translateY(0)" },
        },
        "wz-fade-out": {
          from: { opacity: "1" },
          to:   { opacity: "0" },
        },
        "wz-blink": {
          "0%, 100%": { opacity: "1" },
          "50%":       { opacity: "0.25" },
        },
        "wz-countdown": {
          from: { width: "100%" },
          to:   { width: "0%" },
        },
      },
      animation: {
        "wz-slide-up":        "wz-slide-up 0.25s cubic-bezier(0.16,1,0.3,1) both",
        "wz-slide-up-banner": "wz-slide-up-banner 0.22s cubic-bezier(0.16,1,0.3,1) both",
        "wz-blink":           "wz-blink 1.4s steps(2,start) infinite",
      },
    },
  },
  plugins: [],
};
