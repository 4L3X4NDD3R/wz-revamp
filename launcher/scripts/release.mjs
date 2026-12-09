// npm run release: signed 32-bit build + release/ folder + updater manifest.
// Signing key: TAURI_PRIVATE_KEY (contents or path) or the file at
// TAURI_PRIVATE_KEY_PATH (default ~/.tauri/warzone-launcher.key). Never commit it.
import { spawnSync } from "child_process";
import fs from "fs";
import os from "os";
import path from "path";
import { fileURLToPath } from "url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const env = { ...process.env };

if (!env.TAURI_PRIVATE_KEY) {
  const keyPath =
    env.TAURI_PRIVATE_KEY_PATH ||
    path.join(os.homedir(), ".tauri", "warzone-launcher.key");
  if (!fs.existsSync(keyPath)) {
    console.error(`release: signing key not found at ${keyPath}`);
    process.exit(1);
  }
  env.TAURI_PRIVATE_KEY = fs.readFileSync(keyPath, "utf8").trim();
}
if (env.TAURI_KEY_PASSWORD === undefined) env.TAURI_KEY_PASSWORD = "";

function run(cmd, args) {
  const r = spawnSync(cmd, args, { cwd: root, env, stdio: "inherit", shell: true });
  if (r.status !== 0) {
    console.error(`release: "${cmd} ${args.join(" ")}" failed`);
    process.exit(r.status ?? 1);
  }
}

// `npx tauri` cannot resolve the CLI in this workspace; go through the npm script.
run("npm", ["run", "tauri", "--", "build", "-t", "i686-pc-windows-msvc"]);
run("node", ["scripts/publish-release.mjs"]);
run("node", ["scripts/make-update-manifest.mjs", ...process.argv.slice(2).map((a) => JSON.stringify(a))]);
