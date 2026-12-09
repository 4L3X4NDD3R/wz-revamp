// Builds release/updater/ for the Tauri updater after `tauri build`:
//   latest.json                              -> upload to <base>/latest.json
//   Warzone-Launcher_<ver>_x86-setup.nsis.zip -> upload to <base>/<same name>
// Base URL: WZ_UPDATE_BASE_URL (default: R2 launcher/ folder, see tauri.conf.json).
// Release notes: WZ_RELEASE_NOTES="..." or `node make-update-manifest.mjs "notes"`.
import fs from "fs";
import path from "path";
import { fileURLToPath } from "url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const conf = JSON.parse(
  fs.readFileSync(path.join(root, "src-tauri", "tauri.conf.json"), "utf8")
);
const version = conf.package.version;
const baseUrl = (
  process.env.WZ_UPDATE_BASE_URL ||
  "https://pub-c6387e693b9441209fa888a5071ae879.r2.dev/launcher"
).replace(/\/+$/, "");
const notes = process.argv[2] || process.env.WZ_RELEASE_NOTES || "";

const dirs = [];
if (process.env.CARGO_TARGET_DIR) {
  dirs.push(path.join(process.env.CARGO_TARGET_DIR, "i686-pc-windows-msvc", "release", "bundle", "nsis"));
}
dirs.push(path.join(root, "src-tauri", "target", "i686-pc-windows-msvc", "release", "bundle", "nsis"));

let zip = null;
for (const dir of dirs) {
  if (!fs.existsSync(dir)) continue;
  const name = fs
    .readdirSync(dir)
    .find((n) => n.includes(`_${version}_`) && n.endsWith("-setup.nsis.zip"));
  if (name) {
    zip = path.join(dir, name);
    break;
  }
}

if (!zip) {
  console.error(`updater: no *_${version}_*-setup.nsis.zip found. Was TAURI_PRIVATE_KEY set during the build?`);
  process.exit(1);
}
const sigPath = `${zip}.sig`;
if (!fs.existsSync(sigPath)) {
  console.error(`updater: missing signature ${sigPath}`);
  process.exit(1);
}

const outDir = path.join(root, "release", "updater");
fs.rmSync(outDir, { recursive: true, force: true });
fs.mkdirSync(outDir, { recursive: true });

const publishedName = `Warzone-Launcher_${version}_x86-setup.nsis.zip`;
fs.copyFileSync(zip, path.join(outDir, publishedName));

const entry = {
  signature: fs.readFileSync(sigPath, "utf8").trim(),
  url: `${baseUrl}/${publishedName}`,
};
const manifest = {
  version,
  notes,
  pub_date: new Date().toISOString(),
  // Tauri 1 resolves a 32-bit Windows build to "windows-i686".
  platforms: { "windows-i686": entry },
};
fs.writeFileSync(path.join(outDir, "latest.json"), JSON.stringify(manifest, null, 2));

console.log(`updater: v${version} -> ${outDir}`);
console.log(`updater: upload both files to ${baseUrl}/ (zip first, latest.json last)`);
