import { invoke } from "@tauri-apps/api";

export interface ScriptScanResult {
  ok: boolean;
  violations: string[];
}

/**
 * Scans the GTA folder for scripts/ASIs not on the allow list.
 * The allow list includes the hashes published in R2 (mods/updates and
 * mods/suggested); refresh it first so a mod added to suggested.json is
 * accepted without waiting for a full client sync. Required files that changed
 * in mods/updates (warzone.asi, ...) are downloaded here too: the full client
 * sync is skipped when the files look ready, so without this an outdated
 * warzone.asi was flagged instead of updated. Network errors are ignored: the
 * scan then uses the last saved copy.
 */
export async function scanClientScripts(
  gtaPath: string,
  modsUrl?: string,
  progress?: (msg: string) => void
): Promise<ScriptScanResult> {
  if (modsUrl) {
    try {
      const files = await invoke<string[]>("check_mods_updates", { modsUrl, gtaPath });
      if (files.length > 0) {
        progress?.("Actualizando archivos del juego...");
        await invoke("download_mods_update", { modsUrl, files, gtaPath });
      }
    } catch (e) {
      console.warn("mods update before script scan failed:", e);
    }
  }
  return invoke<ScriptScanResult>("scan_script_whitelist", { gtaPath });
}

export function formatScriptViolationDetail(violations: string[]): string {
  if (violations.length === 0) {
    return "";
  }

  const fileList = violations
    .map((file) => `- ${file.replace(/\//g, "\\")}`)
    .join("\n");

  return (
    "Se encontraron archivos no autorizados en la carpeta del juego.\n\n" +
    `Archivos detectados (${violations.length}):\n${fileList}\n\n` +
    "Borrá esos archivos o dejá solo los permitidos y volvé a pulsar JUGAR."
  );
}
