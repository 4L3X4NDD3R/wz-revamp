import { fs, invoke, path } from "@tauri-apps/api";
import { tempdir } from "@tauri-apps/api/os";
import { appWindow } from "@tauri-apps/api/window";
import { formatBytes } from "./helpers";

export type GtaInstallPhase =
  | "select_folder"
  | "downloading"
  | "extracting"
  | "verifying"
  | "done";

export interface GtaInstallProgress {
  phase: GtaInstallPhase;
  percent: number;
  downloaded: number;
  total: number;
  message: string;
}

export interface GtaInstallResult {
  ok: boolean;
  gtaPath?: string;
  cancelled?: boolean;
  message: string;
}

const ARCHIVE_NAME = "warzone-gta-base.rar";

function archiveFileName(url: string): string {
  const clean = url.split("?")[0].split("#")[0];
  const ext = clean.split(".").pop()?.toLowerCase();
  if (ext === "zip" || ext === "rar" || ext === "7z") {
    return `warzone-gta-base.${ext}`;
  }
  return ARCHIVE_NAME;
}

/** Convert Google Drive view/share links into a direct download URL. */
export function resolveDirectDownloadUrl(url: string): string {
  const trimmed = (url || "").trim();
  if (!trimmed) return trimmed;

  const fileMatch = trimmed.match(/drive\.google\.com\/file\/d\/([^/]+)/i);
  if (fileMatch?.[1]) {
    return `https://drive.usercontent.google.com/download?id=${fileMatch[1]}&export=download&confirm=t`;
  }

  const openMatch = trimmed.match(
    /drive\.google\.com\/open\?[^#]*id=([^&]+)/i
  );
  if (openMatch?.[1]) {
    return `https://drive.usercontent.google.com/download?id=${openMatch[1]}&export=download&confirm=t`;
  }

  if (
    /drive\.google\.com\/uc\?/i.test(trimmed) ||
    /drive\.usercontent\.google\.com\/download\?/i.test(trimmed)
  ) {
    const idMatch = trimmed.match(/[?&]id=([^&]+)/i);
    if (idMatch?.[1]) {
      return `https://drive.usercontent.google.com/download?id=${idMatch[1]}&export=download&confirm=t`;
    }
  }

  return trimmed;
}

function progressMessage(
  phase: GtaInstallPhase,
  percent: number,
  downloaded: number,
  total: number
): string {
  switch (phase) {
    case "select_folder":
      return "Elegí la carpeta de instalación…";
    case "downloading":
      if (total > 0) {
        return `Descargando GTA... ${Math.floor(percent)}% (${formatBytes(downloaded)} / ${formatBytes(total)})`;
      }
      return `Descargando GTA... ${formatBytes(downloaded)}`;
    case "extracting":
      return "Extrayendo archivos del juego...";
    case "verifying":
      return "Verificando instalacion...";
    case "done":
      return "Instalacion lista";
    default:
      return "";
  }
}

/**
 * First-run managed GTA install:
 * pick folder -> download base archive -> extract -> locate gta_sa.exe -> mark install.
 */
export async function installWarzoneGtaBase(
  downloadUrl: string,
  onProgress?: (progress: GtaInstallProgress) => void
): Promise<GtaInstallResult> {
  const url = resolveDirectDownloadUrl(downloadUrl || "");
  if (!url) {
    return {
      ok: false,
      message: "falta el link de descarga del juego base (gta_rar_url)",
    };
  }

  const emit = (
    phase: GtaInstallPhase,
    percent: number,
    downloaded = 0,
    total = 0
  ) => {
    onProgress?.({
      phase,
      percent,
      downloaded,
      total,
      message: progressMessage(phase, percent, downloaded, total),
    });
  };

  emit("select_folder", 0);

  const selected = await invoke<string | null>("select_installation_folder");
  if (!selected) {
    return { ok: false, cancelled: true, message: "instalacion cancelada" };
  }

  const installRoot = await path.join(selected, "Warzone GTA");
  await fs.createDir(installRoot, { recursive: true });

  // Drop a single archive root folder so files land in Warzone GTA itself.
  await invoke("flatten_gta_wrapper", { root: installRoot });

  // Resume if a previous managed install already exists in this folder tree.
  const existingRoot = await invoke<string | null>("find_gta_sa_root", {
    root: installRoot,
  });
  if (existingRoot) {
    const alreadyMarked = await invoke<boolean>("is_warzone_gta_install", {
      path: existingRoot,
    });
    if (alreadyMarked || (await invoke<boolean>("check_gta_installed", { path: existingRoot }))) {
      await invoke("mark_warzone_gta_install", { path: existingRoot });
      emit("done", 100);
      return {
        ok: true,
        gtaPath: existingRoot.replace(/\\/g, "/"),
        message: "instalacion existente reutilizada",
      };
    }
  }

  const tempDir = await tempdir();
  const archivePath = await path.join(tempDir, archiveFileName(url));

  emit("downloading", 0);
  const unlisten = await appWindow.listen<{ downloaded: number; total: number }>(
    "gta-download-progress",
    (event) => {
      const downloaded = Number(event.payload?.downloaded) || 0;
      const total = Number(event.payload?.total) || 0;
      const percent =
        total > 0 ? Math.min(99.9, (downloaded * 100) / total) : 0;
      emit("downloading", percent, downloaded, total);
    }
  );
  try {
    await invoke("download_gta_rar", { url, outputPath: archivePath });
  } catch (error) {
    return {
      ok: false,
      message: `error al descargar: ${String(error)}`,
    };
  } finally {
    unlisten();
  }
  emit("downloading", 100);

  emit("extracting", 0);
  try {
    await invoke("extract_gta_rar", {
      rarPath: archivePath,
      outputDir: installRoot,
    });
  } catch (error) {
    return {
      ok: false,
      message: `error al extraer: ${String(error)}`,
    };
  } finally {
    try {
      await fs.removeFile(archivePath);
    } catch {
      // temp cleanup is best-effort
    }
  }

  emit("verifying", 0);
  const gtaPath = await invoke<string | null>("find_gta_sa_root", {
    root: installRoot,
  });
  if (!gtaPath) {
    return {
      ok: false,
      message: "gta_sa.exe no encontrado tras la extraccion",
    };
  }

  await invoke("mark_warzone_gta_install", { path: gtaPath });
  emit("done", 100);

  return {
    ok: true,
    gtaPath: gtaPath.replace(/\\/g, "/"),
    message: "juego base instalado",
  };
}
