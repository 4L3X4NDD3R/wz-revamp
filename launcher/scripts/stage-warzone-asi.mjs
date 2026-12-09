// Copies the built warzone-client DLL to client-mods/updates/warzone.asi and
// writes updates.json for R2 (mods/updates/).
//
// The manifest is based on the one currently published on R2, so nothing
// uploaded by hand is lost. When warzone.asi changes, the previous hash stays
// listed with "allow_only": players who have not re-synced yet are not blocked
// by the script check, and launchers >= 1.6.5 never download from those entries.
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ASI_PATH = "warzone.asi";
const KEEP_PREVIOUS = 5;
const PUBLISHED_URL =
  "https://pub-c6387e693b9441209fa888a5071ae879.r2.dev/mods/updates/updates.json";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const built = path.join(root, "warzone-client", "target", "i686-pc-windows-msvc", "release", "warzone_client.dll");
const updatesDir = path.join(root, "client-mods", "updates");
const asi = path.join(updatesDir, ASI_PATH);
const manifestPath = path.join(updatesDir, "updates.json");

async function loadBaseManifest() {
  try {
    const res = await fetch(`${PUBLISHED_URL}?nc=${Date.now()}`, { cache: "no-store" });
    if (res.ok) {
      console.log("base manifest: published updates.json from R2");
      return await res.json();
    }
    console.warn(`R2 updates.json returned ${res.status}, using the local copy`);
  } catch (e) {
    console.warn(`R2 updates.json unreachable (${e.message}), using the local copy`);
  }
  try {
    return JSON.parse(fs.readFileSync(manifestPath, "utf8"));
  } catch {
    return { files: [] };
  }
}

fs.mkdirSync(updatesDir, { recursive: true });
fs.copyFileSync(built, asi);
const hash = crypto.createHash("md5").update(fs.readFileSync(asi)).digest("hex");

const manifest = await loadBaseManifest();
const files = Array.isArray(manifest.files) ? manifest.files : [];
const others = files.filter((f) => f.path !== ASI_PATH);
const asiEntries = files.filter((f) => f.path === ASI_PATH);

// Every hash this path had before (current first, then older allow_only ones).
const previous = [];
for (const f of [...asiEntries.filter((f) => !f.allow_only), ...asiEntries.filter((f) => f.allow_only)]) {
  const h = String(f.hash || "").toLowerCase();
  if (h && h !== hash && !previous.includes(h)) previous.push(h);
}

// Every other file kept in client-mods/updates (MoonLoader runtime, etc.) is a
// required download too: list it with its current hash, replacing any entry the
// published manifest had for that path.
function listFiles(dir, rel = "") {
  const out = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const relPath = rel ? `${rel}/${entry.name}` : entry.name;
    if (entry.isDirectory()) out.push(...listFiles(path.join(dir, entry.name), relPath));
    else out.push(relPath);
  }
  return out;
}
const localFiles = listFiles(updatesDir)
  .filter((p) => p !== ASI_PATH && p !== "updates.json")
  .sort()
  .map((p) => ({
    path: p,
    hash: crypto.createHash("md5").update(fs.readFileSync(path.join(updatesDir, p))).digest("hex"),
  }));
const localPaths = new Set(localFiles.map((f) => f.path));

manifest.files = [
  { path: ASI_PATH, hash },
  ...previous.slice(0, KEEP_PREVIOUS).map((h) => ({ path: ASI_PATH, hash: h, allow_only: true })),
  ...others.filter((f) => !localPaths.has(f.path)),
  ...localFiles,
];
fs.writeFileSync(manifestPath, JSON.stringify(manifest, null, 2) + "\n");
console.log(`warzone.asi ${hash} (+${Math.min(previous.length, KEEP_PREVIOUS)} previous allowed) -> ${path.relative(root, manifestPath)}`);
