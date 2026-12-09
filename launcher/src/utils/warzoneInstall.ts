import { fs, invoke, path } from "@tauri-apps/api";
import { appWindow } from "@tauri-apps/api/window";
import { validFileChecksums } from "../constants/app";
import { resolveDirectDownloadUrl } from "./gtaBaseInstall";
import { formatBytes } from "./helpers";
import { LauncherConfig } from "./launcherConfig";

/** Warzone always connects with SA-MP 0.3.DL */
export const WARZONE_SAMP_VERSION = "03DL_samp.dll" as const;

export type ClientFileStatus =
  | "unknown"
  | "missing_gta"
  | "checking"
  | "syncing"
  | "ready"
  | "error";

export interface SyncClientResult {
  ok: boolean;
  needsAdmin?: boolean;
  message: string;
}

const SA_ESSENTIALS_FILES = [
  // warzone.asi loads samp.dll/omp-client.dll from inside the game (no
  // injection); it comes from mods/updates and needs the vorbisFile ASI loader.
  "warzone.asi",
  "vorbisFile.dll",
  "vorbisHooked.dll",
  "CLEO.asi",
  "modloader.asi",
  "modloader/_ESSENTIALS/SilentPatch/SilentPatchSA.asi",
];

const getSharedPath = async () => {
  const dir = await path.appLocalDataDir();
  return path.join(dir, "samp", "shared");
};

export async function getWarzoneSampDllSourcePath(): Promise<string> {
  const info = validFileChecksums.get(WARZONE_SAMP_VERSION);
  if (!info) {
    throw new Error("missing 0.3.DL resource metadata");
  }
  const dir = await path.appLocalDataDir();
  return path.join(dir, info.path, info.name);
}

/** Copies launcher-managed SA-MP 0.3.DL into the GTA folder as samp.dll */
export async function deployWarzoneSampDll(gtaPath: string): Promise<void> {
  const source = await getWarzoneSampDllSourcePath();
  if (!(await fs.exists(source))) {
    throw new Error(
      "samp 0.3.DL not found in launcher data; restart the launcher to download client files"
    );
  }
  const dest = await path.join(gtaPath, "samp.dll");
  await fs.copyFile(source, dest);
}

export async function listMissingClientFiles(gtaPath: string): Promise<string[]> {
  const missing: string[] = [];

  const gtaOk = await invoke<boolean>("check_gta_installed", { path: gtaPath });
  if (!gtaOk) missing.push("gta_sa.exe");

  const sampDll = await path.join(gtaPath, "samp.dll");
  if (!(await fs.exists(sampDll))) missing.push("samp.dll");

  const d3dx = await path.join(gtaPath, "d3dx9_25.dll");
  if (!(await fs.exists(d3dx))) missing.push("d3dx9_25.dll");

  const ompDll = await path.join(gtaPath, "omp-client.dll");
  if (!(await fs.exists(ompDll))) missing.push("omp-client.dll");

  const cefOk = await invoke<boolean>("check_cef_installed", { gtaPath });
  if (!cefOk) missing.push("cef.asi");

  for (const rel of SA_ESSENTIALS_FILES) {
    const target = await path.join(gtaPath, ...rel.split("/"));
    if (!(await fs.exists(target))) missing.push(rel);
  }

  // Present files must also match the expected hash: another SA-MP installer
  // (e.g. 0.3.7 pointed at this folder) can replace them with other versions.
  const present: { target: string; label: string; checksum: string }[] = [];
  for (const file of validFileChecksums.values()) {
    if (!file.requiredInGameDir) continue;
    const rel = file.path.replace("samp/shared/", "");
    const target = rel
      ? await path.join(gtaPath, rel, file.name)
      : await path.join(gtaPath, file.name);
    const label = rel ? `${rel}/${file.name}` : file.name;
    if (!(await fs.exists(target))) {
      missing.push(label);
    } else {
      present.push({ target, label, checksum: file.checksum.toLowerCase() });
    }
  }

  if (present.length > 0) {
    try {
      const sums = await invoke<string[]>("get_checksum_of_files", {
        list: present.map((p) => p.target),
      });
      sums.forEach((entry, i) => {
        const hash = entry.slice(entry.lastIndexOf("|") + 1).toLowerCase();
        if (hash !== present[i].checksum) {
          missing.push(`${present[i].label} (version distinta)`);
        }
      });
    } catch (e) {
      // Unreadable file (locked/permissions): treat as needing a re-copy.
      console.warn("samp file checksum failed:", e);
      missing.push("archivos SA-MP (no se pudieron verificar)");
    }
  }

  return missing;
}

export async function areWarzoneClientFilesPresent(
  gtaPath: string
): Promise<boolean> {
  return (await listMissingClientFiles(gtaPath)).length === 0;
}

/** Resolve GitHub latest CEF zip and update GTA install when the tag differs. */
export async function ensureCefBundleUpToDate(
  gtaPath: string,
  config: LauncherConfig,
  onProgress?: (message: string) => void
): Promise<SyncClientResult> {
  try {
    onProgress?.("Verificando CEF...");
    await invoke("download_cef_bundle", {
      url:
        config.downloads.cef_bundle_url ||
        "https://github.com/aurora-mp/omp-cef/releases/latest",
      gtaPath,
    });
    return { ok: true, message: "cef ready" };
  } catch (e) {
    const msg = String(e);
    if (msg.includes("need_admin") || msg.includes("Access denied")) {
      return { ok: false, needsAdmin: true, message: "need_admin" };
    }
    return { ok: false, message: msg };
  }
}

/** Downloads SA Essentials into the GTA folder when the pack is missing or outdated. */
export async function ensureSaEssentials(
  gtaPath: string,
  config: LauncherConfig,
  onProgress?: (message: string) => void,
  onDownload?: (percent: number) => void
): Promise<SyncClientResult> {
  const url = resolveDirectDownloadUrl(config.downloads.sa_essentials_url || "");
  if (!url) {
    return { ok: false, message: "falta el link de SA Essentials" };
  }

  onProgress?.("Verificando SA Essentials...");
  let sawProgress = false;
  const unlisten = await appWindow.listen<{ downloaded: number; total: number }>(
    "essentials-download-progress",
    (event) => {
      sawProgress = true;
      const downloaded = Number(event.payload?.downloaded) || 0;
      const total = Number(event.payload?.total) || 0;
      const percent = total > 0 ? Math.min(99.9, (downloaded * 100) / total) : 0;
      onDownload?.(percent);
      if (total > 0) {
        onProgress?.(
          `Descargando SA Essentials... ${Math.floor(percent)}% (${formatBytes(downloaded)} / ${formatBytes(total)})`
        );
      } else {
        onProgress?.(`Descargando SA Essentials... ${formatBytes(downloaded)}`);
      }
    }
  );

  try {
    await invoke("install_sa_essentials", { url, gtaPath });
    if (sawProgress) onDownload?.(100);
    return { ok: true, message: "sa essentials ready" };
  } catch (e) {
    const msg = String(e);
    if (msg.includes("need_admin") || msg.includes("Access denied")) {
      return { ok: false, needsAdmin: true, message: "need_admin" };
    }
    return { ok: false, message: msg };
  } finally {
    unlisten();
  }
}

export async function syncWarzoneClientFiles(
  gtaPath: string,
  config: LauncherConfig,
  onProgress?: (message: string) => void,
  onDownload?: (percent: number) => void
): Promise<SyncClientResult> {
  const progress = (msg: string) => onProgress?.(msg);

  const gtaOk = await invoke<boolean>("check_gta_installed", { path: gtaPath });
  if (!gtaOk) {
    return { ok: false, message: "gta_sa.exe not found in selected folder" };
  }

  try {
    progress("Copiando archivos SA-MP...");
    const shared = await getSharedPath();
    await invoke("copy_files_to_gtasa", { src: shared, gtasaDir: gtaPath });
    progress("Instalando SA-MP 0.3.DL...");
    await deployWarzoneSampDll(gtaPath);
    progress("Instalando DirectX de SA-MP...");
    await invoke("deploy_samp_runtime", { gtaPath });
  } catch (e) {
    const msg = String(e);
    if (msg.includes("need_admin") || msg.includes("Access denied")) {
      return { ok: false, needsAdmin: true, message: "need_admin" };
    }
    return { ok: false, message: msg };
  }

  try {
    const ompInstalled = await invoke<boolean>("check_omp_installed", {
      gtaPath,
    });
    const dir = await path.appLocalDataDir();
    const ompInData = await path.join(dir, "omp", "omp-client.dll");
    const ompInGta = await path.join(gtaPath, "omp-client.dll");

    if (!ompInstalled) {
      progress("Descargando cliente open.mp...");
      await invoke("download_omp_client", {
        url: config.downloads.omp_client_url,
        gtaPath,
      });
    } else if (await fs.exists(ompInData)) {
      await fs.copyFile(ompInData, ompInGta);
    }

    if (await fs.exists(ompInGta)) {
      try {
        await fs.createDir(await path.join(dir, "omp"), { recursive: true });
        await fs.copyFile(ompInGta, ompInData);
      } catch {
        // keep gta copy; inject resolves gta path as fallback
      }
    }
  } catch (e) {
    return { ok: false, message: String(e) };
  }

  const cefResult = await ensureCefBundleUpToDate(gtaPath, config, progress);
  if (!cefResult.ok) return cefResult;

  const essentials = await ensureSaEssentials(
    gtaPath,
    config,
    progress,
    onDownload
  );
  if (!essentials.ok) return essentials;

  if (config.downloads.mods_updates_url) {
    try {
      progress("Verificando mods del servidor...");
      const files = await invoke<string[]>("check_mods_updates", {
        modsUrl: config.downloads.mods_updates_url,
        gtaPath,
      });
      if (files.length > 0) {
        progress("Descargando mods...");
        await invoke("download_mods_update", {
          modsUrl: config.downloads.mods_updates_url,
          files,
          gtaPath,
        });
      }
    } catch (e) {
      return { ok: false, message: String(e) };
    }
  }

  const missing = await listMissingClientFiles(gtaPath);
  if (missing.length > 0) {
    return {
      ok: false,
      message: `faltan archivos: ${missing.join(", ")}`,
    };
  }

  return { ok: true, message: "ready" };
}

export interface VerifyClientResult {
  ok: boolean;
  needsAdmin?: boolean;
  gtaRunning?: boolean;
  /** Human-readable list of what was broken and got fixed. */
  repaired: string[];
  message: string;
}

const isAdminError = (msg: string) =>
  msg.includes("need_admin") || msg.includes("Access denied");

/**
 * Checks every file the launcher installs (not the base GTA) against its known
 * hash and reinstalls only what is missing or different: SA-MP 0.3.DL files,
 * omp-client, the CEF bundle (manifest on R2), SA Essentials and server mods.
 */
export async function verifyAndRepairClientFiles(
  gtaPath: string,
  config: LauncherConfig,
  onProgress?: (message: string) => void,
  onDownload?: (percent: number) => void
): Promise<VerifyClientResult> {
  const progress = (msg: string) => onProgress?.(msg);
  const repaired: string[] = [];
  const fail = (e: unknown): VerifyClientResult => {
    const msg = String(e);
    return isAdminError(msg)
      ? { ok: false, needsAdmin: true, repaired, message: "need_admin" }
      : { ok: false, repaired, message: msg };
  };

  if (!(await invoke<boolean>("check_gta_installed", { path: gtaPath }))) {
    return { ok: false, repaired, message: "no se encontro gta_sa.exe" };
  }
  if (await invoke<boolean>("is_gta_running")) {
    return {
      ok: false,
      gtaRunning: true,
      repaired,
      message: "cerra el juego antes de verificar",
    };
  }

  try {
    // SA-MP 0.3.DL files and DirectX runtime: local copies, cheap to refresh.
    progress("Verificando SA-MP...");
    const before = await listMissingClientFiles(gtaPath);
    const sampBad = before.filter(
      (f) => !f.startsWith("cef") && !f.startsWith("omp-client") && f !== "gta_sa.exe"
        && !SA_ESSENTIALS_FILES.includes(f)
    );
    const shared = await getSharedPath();
    await invoke("copy_files_to_gtasa", { src: shared, gtasaDir: gtaPath });
    await deployWarzoneSampDll(gtaPath);
    await invoke("deploy_samp_runtime", { gtaPath });
    repaired.push(...sampBad);

    // omp-client.dll is ~2 MB: always download a fresh copy.
    progress("Verificando cliente open.mp...");
    const ompInGta = await path.join(gtaPath, "omp-client.dll");
    const oldOmp = (await fs.exists(ompInGta))
      ? (await invoke<string[]>("get_checksum_of_files", { list: [ompInGta] }))[0]
      : "";
    await invoke("download_omp_client", {
      url: config.downloads.omp_client_url,
      gtaPath,
    });
    const newOmp = (await invoke<string[]>("get_checksum_of_files", { list: [ompInGta] }))[0];
    if (oldOmp !== newOmp) repaired.push("omp-client.dll");
    try {
      const dir = await path.appLocalDataDir();
      await fs.createDir(await path.join(dir, "omp"), { recursive: true });
      await fs.copyFile(ompInGta, await path.join(dir, "omp", "omp-client.dll"));
    } catch {
      // the GTA copy is the one the game loads
    }

    const cefUrl =
      config.downloads.cef_bundle_url ||
      "https://github.com/aurora-mp/omp-cef/releases/latest";
    progress("Verificando CEF...");
    const cefBad = await invoke<string[]>("verify_cef_bundle", { url: cefUrl, gtaPath });
    if (cefBad.length > 0) {
      progress("Reinstalando CEF (puede tardar)...");
      await invoke("download_cef_bundle", { url: cefUrl, gtaPath, force: true });
      const still = await invoke<string[]>("verify_cef_bundle", { url: cefUrl, gtaPath });
      if (still.length > 0) {
        return { ok: false, repaired, message: `CEF sigue roto: ${still.slice(0, 3).join(", ")}` };
      }
      repaired.push(
        cefBad.length <= 3 ? `CEF (${cefBad.join(", ")})` : `CEF (${cefBad.length} archivos)`
      );
    }
  } catch (e) {
    return fail(e);
  }

  const essentialsMissing = (
    await Promise.all(
      SA_ESSENTIALS_FILES.filter((f) => f !== "warzone.asi").map(async (rel) =>
        (await fs.exists(await path.join(gtaPath, ...rel.split("/")))) ? null : rel
      )
    )
  ).filter((f): f is string => f !== null);
  const essentials = await ensureSaEssentials(gtaPath, config, progress, onDownload);
  if (!essentials.ok) {
    return essentials.needsAdmin
      ? { ok: false, needsAdmin: true, repaired, message: "need_admin" }
      : { ok: false, repaired, message: essentials.message };
  }
  if (essentialsMissing.length > 0) repaired.push(`SA Essentials (${essentialsMissing.join(", ")})`);

  if (config.downloads.mods_updates_url) {
    try {
      progress("Verificando mods del servidor...");
      const files = await invoke<string[]>("check_mods_updates", {
        modsUrl: config.downloads.mods_updates_url,
        gtaPath,
      });
      if (files.length > 0) {
        progress("Descargando mods del servidor...");
        await invoke("download_mods_update", {
          modsUrl: config.downloads.mods_updates_url,
          files,
          gtaPath,
        });
        repaired.push(...files);
      }
    } catch (e) {
      return fail(e);
    }
  }

  const missing = await listMissingClientFiles(gtaPath);
  if (missing.length > 0) {
    return { ok: false, repaired, message: `siguen faltando: ${missing.join(", ")}` };
  }
  return { ok: true, repaired, message: "ok" };
}

export function shortenPath(fullPath: string, maxLen = 36): string {
  if (!fullPath) return "No configurada";
  if (fullPath.length <= maxLen) return fullPath;
  const start = fullPath.slice(0, 14);
  const end = fullPath.slice(-18);
  return `${start}...${end}`;
}
