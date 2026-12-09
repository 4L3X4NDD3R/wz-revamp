import { getVersion } from "@tauri-apps/api/app";
import { relaunch } from "@tauri-apps/api/process";
import { checkUpdate, installUpdate } from "@tauri-apps/api/updater";
import { DEBUG_MODE } from "../constants/app";
import { useMessageBox } from "../states/messageModal";
import { compareVersions, ensureRemoteConfig } from "./remoteConfig";

export interface LauncherUpdateResult {
  /** true while this launcher is older than min_launcher_version (play is blocked). */
  mustUpdate: boolean;
}

let started: Promise<LauncherUpdateResult> | null = null;

async function installAndRelaunch(version: string) {
  const { showMessageBox, hideMessageBox } = useMessageBox.getState();
  showMessageBox({
    title: "Actualizando launcher",
    description: `Descargando la versión ${version}. El launcher se reinicia solo al terminar.`,
    boxWidth: 420,
    buttons: [],
  });
  try {
    await installUpdate();
    await relaunch();
  } catch (e) {
    showMessageBox({
      title: "No se pudo actualizar",
      description: `Error: ${String(
        e
      )}\n\nVolvé a abrir el launcher para reintentar, o descargá la última versión desde el Discord.`,
      boxWidth: 460,
      buttons: [{ title: "Cerrar", onPress: hideMessageBox }],
    });
  }
}

async function run(): Promise<LauncherUpdateResult> {
  if (DEBUG_MODE) return { mustUpdate: false };

  const [current, remote] = await Promise.all([
    getVersion(),
    ensureRemoteConfig(),
  ]);
  const minVersion = remote.min_launcher_version?.trim();
  const mustUpdate =
    !!minVersion && compareVersions(current, minVersion) < 0;

  const { showMessageBox, hideMessageBox } = useMessageBox.getState();

  let available: { version: string; notes: string } | null = null;
  try {
    const { shouldUpdate, manifest } = await checkUpdate();
    if (shouldUpdate && manifest) {
      available = { version: manifest.version, notes: manifest.body || "" };
    }
  } catch (e) {
    console.warn("launcher update check failed:", e);
  }

  if (available) {
    // Install right away, no prompt: an outdated launcher may not handle the
    // files the server ships (mods/updates), so players should not stay on it.
    void installAndRelaunch(available.version);
  } else if (mustUpdate) {
    showMessageBox({
      title: "Launcher desactualizado",
      description: `Tu launcher (v${current}) ya no es compatible con el servidor. Se necesita la v${minVersion} o superior. Descargá la última versión desde el Discord.`,
      boxWidth: 460,
      buttons: [{ title: "Entendido", onPress: hideMessageBox }],
    });
  }

  return { mustUpdate };
}

/** Checks for a launcher update once per session and installs it if there is one. */
export function checkLauncherUpdate(): Promise<LauncherUpdateResult> {
  if (!started) {
    started = run().catch((e) => {
      console.warn("launcher update flow failed:", e);
      return { mustUpdate: false };
    });
  }
  return started;
}
