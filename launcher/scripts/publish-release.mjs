import fs from "fs";
import os from "os";
import path from "path";
import { fileURLToPath } from "url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const releaseDir = path.join(root, "release");
const exeName = "Warzone Launcher.exe";
const setupName = "Warzone Launcher Setup.exe";
const releaseNames = new Set([
  exeName,
  setupName,
  "warzone.asi",
  "warzone-client.dll",
  "warzone-splash.png",
  "d3dx9_25.dll",
  "updater",
]);

function exists(filePath) {
  try {
    return fs.statSync(filePath).isFile();
  } catch {
    return false;
  }
}

function candidateDirs() {
  const dirs = [];
  if (process.env.CARGO_TARGET_DIR) {
    dirs.push(
      path.join(process.env.CARGO_TARGET_DIR, "i686-pc-windows-msvc", "release")
    );
  }
  dirs.push(path.join(root, "src-tauri", "target", "i686-pc-windows-msvc", "release"));
  return dirs;
}

function newestExe() {
  let best = null;
  for (const dir of candidateDirs()) {
    if (!fs.existsSync(dir)) continue;
    for (const name of fs.readdirSync(dir)) {
      const lower = name.toLowerCase();
      if (!lower.startsWith("warzone launcher") || !lower.endsWith(".exe")) continue;
      if (lower.includes("setup") || lower.includes(".old")) continue;
      const full = path.join(dir, name);
      if (!exists(full)) continue;
      const stat = fs.statSync(full);
      if (!best || stat.mtimeMs > best.mtimeMs) {
        best = { full, dir, mtimeMs: stat.mtimeMs };
      }
    }
  }
  return best;
}

function newestSetup() {
  let best = null;
  for (const dir of candidateDirs()) {
    const nsisDir = path.join(dir, "bundle", "nsis");
    if (!fs.existsSync(nsisDir)) continue;
    for (const name of fs.readdirSync(nsisDir)) {
      if (!name.toLowerCase().endsWith("-setup.exe")) continue;
      const full = path.join(nsisDir, name);
      if (!exists(full)) continue;
      const stat = fs.statSync(full);
      if (!best || stat.mtimeMs > best.mtimeMs) {
        best = { full, mtimeMs: stat.mtimeMs };
      }
    }
  }
  return best;
}

function sibling(dir, name) {
  const full = path.join(dir, name);
  return exists(full) ? full : null;
}

function isLocked(error) {
  return error && (error.code === "EPERM" || error.code === "EBUSY" || error.code === "EACCES");
}

// A running exe cannot be overwritten. Windows still allows a rename, so the
// locked file leaves the release folder and the new one takes its name.
function moveAside(target) {
  const aside = path.join(
    os.tmpdir(),
    `warzone-release-${Date.now()}-${path.basename(target)}`
  );
  fs.renameSync(target, aside);
  try {
    fs.rmSync(aside, { force: true });
  } catch (error) {
    if (!isLocked(error)) throw error;
    console.log("publish: previous file still open, moved out of release");
  }
}

function removeReleaseEntry(target) {
  try {
    fs.rmSync(target, { recursive: true, force: true });
  } catch (error) {
    if (!isLocked(error)) throw error;
    moveAside(target);
  }
}

function replaceFile(from, to) {
  try {
    if (exists(to)) fs.rmSync(to, { force: true });
    fs.copyFileSync(from, to);
  } catch (error) {
    if (!isLocked(error)) throw error;
    if (exists(to)) moveAside(to);
    fs.copyFileSync(from, to);
  }
}

const built = newestExe();
if (!built) {
  console.error("publish: no Warzone Launcher.exe found");
  process.exit(1);
}

// In-game client; goes to R2 mods/updates/warzone.asi (not inside the installer).
const asi = sibling(path.join(root, "client-mods", "updates"), "warzone.asi");
const splash =
  sibling(built.dir, "warzone-splash.png") ||
  sibling(path.join(root, "src-tauri"), "warzone-splash.png");
const d3dx =
  sibling(built.dir, "d3dx9_25.dll") ||
  sibling(path.join(root, "src-tauri", "extra"), "d3dx9_25.dll");

const staged = new Map([[exeName, built.full]]);
const setup = newestSetup();
if (setup) staged.set(setupName, setup.full);
if (asi) staged.set("warzone.asi", asi);
if (splash) staged.set("warzone-splash.png", splash);
if (d3dx) staged.set("d3dx9_25.dll", d3dx);

fs.mkdirSync(releaseDir, { recursive: true });

for (const name of fs.readdirSync(releaseDir)) {
  if (releaseNames.has(name)) continue;
  removeReleaseEntry(path.join(releaseDir, name));
}

for (const [name, source] of staged) {
  replaceFile(source, path.join(releaseDir, name));
}

console.log("publish: " + path.join(releaseDir, exeName));
if (setup) {
  console.log("publish: " + path.join(releaseDir, setupName));
} else {
  console.log("publish: setup exe not found");
}
