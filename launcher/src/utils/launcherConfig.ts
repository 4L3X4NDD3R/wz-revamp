import { invoke } from "@tauri-apps/api";

export interface LauncherConfig {
  server: {
    ip: string;
    port: number;
    name: string;
  };
  downloads: {
    gta_rar_url: string;
    omp_client_url: string;
    cef_bundle_url: string;
    sa_essentials_url: string;
    mods_updates_url: string;
  };
  social: {
    discord: string;
    facebook: string;
  };
  installation: {
    gta_path: string;
    omp_version: string;
  };
  ui?: {
    loading_image?: string;
    loading_image_path?: string;
    background_image?: string;
  };
}

export async function loadLauncherConfig(): Promise<LauncherConfig> {
  return invoke<LauncherConfig>("get_launcher_config");
}

export async function saveLauncherConfig(config: LauncherConfig): Promise<void> {
  await invoke("save_launcher_config", { config });
}

export async function syncGtaPathToConfig(gtaPath: string): Promise<void> {
  const config = await loadLauncherConfig();
  config.installation.gta_path = gtaPath.replace(/\\/g, "/");
  await saveLauncherConfig(config);
}
