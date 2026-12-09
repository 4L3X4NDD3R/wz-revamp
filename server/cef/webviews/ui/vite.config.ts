import { defineConfig, type Plugin } from "vite";
import react from "@vitejs/plugin-react";
import fs from "fs";
import path from "path";

// Dev preview only. The ODI demo reads the Act 0 evidence from web-app/odi-images.
function odiImagePreview(): Plugin {
  const dir = path.resolve(__dirname, "../../../../web-app/odi-images");
  return {
    name: "odi-image-preview",
    configureServer(server) {
      server.middlewares.use("/odi-images", (req, res, next) => {
        const name = path.basename((req.url ?? "").split("?")[0]);
        const file = path.join(dir, name);
        if (!name || !fs.existsSync(file)) {
          next();
          return;
        }
        res.setHeader("Content-Type", "image/png");
        fs.createReadStream(file).pipe(res);
      });
    },
  };
}

// Dev preview only. ?demo=chat paints a game screenshot from cef/prototypes behind the chat.
function prototypePreview(): Plugin {
  const dir = path.resolve(__dirname, "../../prototypes");
  return {
    name: "prototype-preview",
    configureServer(server) {
      server.middlewares.use("/prototypes", (req, res, next) => {
        const name = path.basename((req.url ?? "").split("?")[0]);
        const file = path.join(dir, name);
        if (!name || !fs.existsSync(file)) {
          next();
          return;
        }
        fs.createReadStream(file).pipe(res);
      });
    },
  };
}

export default defineConfig({
  plugins: [odiImagePreview(), prototypePreview(), react()],
  base: "./",
  resolve: {
    alias: {
      "@shared": path.resolve(__dirname, "../shared/src"),
      "@auth": path.resolve(__dirname, "../auth/src"),
      "@backpack": path.resolve(__dirname, "../backpack/src"),
      "@class": path.resolve(__dirname, "../class/src"),
      "@tops": path.resolve(__dirname, "../tops/src"),
      "@stats": path.resolve(__dirname, "../stats/src"),
      "@callingcard": path.resolve(__dirname, "../callingcard/src"),
      "@season": path.resolve(__dirname, "../season/src"),
      "@perks": path.resolve(__dirname, "../perks/src"),
      "@chat": path.resolve(__dirname, "../chat/src"),
      "@hud": path.resolve(__dirname, "../hud/src"),
    },
  },
  build: {
    outDir: "dist",
    emptyOutDir: true,
    modulePreload: false,
    target: "chrome100",
    cssCodeSplit: false,
    rollupOptions: {
      output: {
        format: "iife",
        name: "WarzoneUi",
        inlineDynamicImports: true,
        entryFileNames: "assets/index.js",
        assetFileNames: "assets/[name][extname]",
        chunkFileNames: "assets/[name].js",
      },
    },
  },
});
