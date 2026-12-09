import { memo, useCallback, useEffect, useRef, useState } from "react";
import { StyleSheet, View } from "react-native";
import { invoke } from "@tauri-apps/api";
import { path } from "@tauri-apps/api";
import { useServerQuery } from "../../hooks/useServerQuery";
import { useSettings } from "../../states/settings";
import { useSettingsModal } from "../../states/settingsModal";
import { useMessageBox } from "../../states/messageModal";
import {
  LauncherConfig,
  loadLauncherConfig,
  syncGtaPathToConfig,
} from "../../utils/launcherConfig";
import {
  scanClientScripts,
  formatScriptViolationDetail,
} from "../../utils/scriptWhitelist";
import {
  areWarzoneClientFilesPresent,
  ClientFileStatus,
  deployWarzoneSampDll,
  ensureCefBundleUpToDate,
  getWarzoneSampDllSourcePath,
  ensureSaEssentials,
  syncWarzoneClientFiles,
  verifyAndRepairClientFiles,
} from "../../utils/warzoneInstall";
import { installWarzoneGtaBase } from "../../utils/gtaBaseInstall";
import { checkLauncherUpdate } from "../../utils/launcherUpdate";
import { ensureRemoteConfig } from "../../utils/remoteConfig";
import { isDefaultPlayerName } from "./helpers";
import MainArea from "./MainArea";
import NicknamePrompt from "./NicknamePrompt";
import Sidebar from "./Sidebar";

const WarzoneLauncher = memo(() => {
  const { nickName, gtasaPath, setGTASAPath, setSampVersion } = useSettings();
  const { visible: settingsVisible } = useSettingsModal();
  const [isInstalling, setIsInstalling] = useState(false);
  const [installProgress, setInstallProgress] = useState("");
  const [downloadPercent, setDownloadPercent] = useState<number | null>(null);
  const [scriptBlockMessage, setScriptBlockMessage] = useState<string | null>(
    null
  );
  const [namePromptVisible, setNamePromptVisible] = useState(false);
  const namePromptShown = useRef(false);
  const [settingsHydrated, setSettingsHydrated] = useState(
    useSettings.persist.hasHydrated()
  );
  const [gtaPath, setGtaPath] = useState<string | null>(null);
  const [config, setConfig] = useState<LauncherConfig | null>(null);
  const [clientStatus, setClientStatus] = useState<ClientFileStatus>("unknown");
  const [clientStatusMessage, setClientStatusMessage] = useState("");
  const prevSettingsVisible = useRef(settingsVisible);
  const syncInFlight = useRef(false);
  const [updateRequired, setUpdateRequired] = useState(false);

  const loadConfig = useCallback(async () => {
    try {
      // Pull server IP / download links published remotely before reading config.
      await ensureRemoteConfig();
      const launcherConfig = await loadLauncherConfig();
      setConfig(launcherConfig);

      // Only accept launcher-managed installs (or a previously saved path with gta_sa.exe).
      // Do not import arbitrary SA-MP registry paths: anticheat expects a clean base.
      const pathToUse =
        launcherConfig.installation.gta_path || gtasaPath || "";

      if (pathToUse) {
        const isInstalled = await invoke<boolean>("check_gta_installed", {
          path: pathToUse,
        });
        if (isInstalled) {
          setGtaPath(pathToUse);
          if (!gtasaPath) {
            setGTASAPath(pathToUse);
          }
        } else {
          setGtaPath(null);
        }
      } else {
        setGtaPath(null);
      }
    } catch (e) {
      console.error("failed to load config:", e);
    }
  }, [gtasaPath, setGTASAPath]);

  useEffect(() => {
    loadConfig();
  }, [loadConfig]);

  useEffect(() => {
    checkLauncherUpdate().then((r) => setUpdateRequired(r.mustUpdate));
  }, []);

  useEffect(() => {
    setSampVersion("03DL_samp.dll");
  }, [setSampVersion]);

  useEffect(() => {
    if (useSettings.persist.hasHydrated()) {
      setSettingsHydrated(true);
      return;
    }
    return useSettings.persist.onFinishHydration(() => {
      setSettingsHydrated(true);
    });
  }, []);

  useEffect(() => {
    if (!settingsHydrated || namePromptShown.current) return;
    if (!isDefaultPlayerName(nickName)) return;
    namePromptShown.current = true;
    setNamePromptVisible(true);
  }, [settingsHydrated, nickName]);

  useEffect(() => {
    if (prevSettingsVisible.current && !settingsVisible) {
      loadConfig();
    }
    prevSettingsVisible.current = settingsVisible;
  }, [settingsVisible, loadConfig]);

  const promptRunAsAdmin = useCallback(() => {
    const { showMessageBox, hideMessageBox } = useMessageBox.getState();
    showMessageBox({
      title: "Permisos de administrador",
      description:
        "El launcher necesita ejecutarse como administrador para copiar archivos al folder de GTA. Pulsa el boton para reiniciar con permisos elevados.",
      boxWidth: 420,
      buttons: [
        {
          title: "Reiniciar como admin",
          onPress: async () => {
            hideMessageBox();
            try {
              await invoke("rerun_as_admin");
            } catch {
              setClientStatus("error");
              setClientStatusMessage("ejecutar como administrador");
            }
          },
        },
        { title: "Cancelar", onPress: hideMessageBox },
      ],
    });
  }, []);

  const runClientSync = useCallback(
    async (targetGtaPath: string, launcherConfig: LauncherConfig) => {
      if (syncInFlight.current) return;
      syncInFlight.current = true;

      const gtaOk = await invoke<boolean>("check_gta_installed", {
        path: targetGtaPath,
      });
      if (!gtaOk) {
        setClientStatus("missing_gta");
        setClientStatusMessage("instala gta san andreas");
        syncInFlight.current = false;
        return;
      }

      setClientStatus("checking");
      setClientStatusMessage("verificando archivos...");

      const alreadyReady = await areWarzoneClientFilesPresent(targetGtaPath);
      if (alreadyReady) {
        try {
          await deployWarzoneSampDll(targetGtaPath);
        } catch (e) {
          setClientStatus("error");
          setClientStatusMessage(String(e));
          syncInFlight.current = false;
          return;
        }

        // Always resolve GitHub latest CEF; Rust skips download when tag matches.
        setClientStatus("checking");
        setClientStatusMessage("verificando cef...");
        const cefResult = await ensureCefBundleUpToDate(
          targetGtaPath,
          launcherConfig,
          (msg) => setClientStatusMessage(msg.toLowerCase())
        );
        if (cefResult.needsAdmin) {
          setClientStatus("error");
          setClientStatusMessage("requiere admin");
          promptRunAsAdmin();
          syncInFlight.current = false;
          return;
        }
        if (!cefResult.ok) {
          setClientStatus("error");
          setClientStatusMessage(cefResult.message);
          syncInFlight.current = false;
          return;
        }

        const essentials = await ensureSaEssentials(
          targetGtaPath,
          launcherConfig,
          (msg) => setClientStatusMessage(msg.toLowerCase()),
          (percent) => setDownloadPercent(percent)
        );
        setDownloadPercent(null);
        if (essentials.needsAdmin) {
          setClientStatus("error");
          setClientStatusMessage("requiere admin");
          promptRunAsAdmin();
          syncInFlight.current = false;
          return;
        }
        if (!essentials.ok) {
          setClientStatus("error");
          setClientStatusMessage(essentials.message);
          syncInFlight.current = false;
          return;
        }

        setClientStatus("ready");
        setClientStatusMessage("archivos listos");
        syncInFlight.current = false;
        return;
      }

      setClientStatus("syncing");
      const result = await syncWarzoneClientFiles(
        targetGtaPath,
        launcherConfig,
        (msg) => setClientStatusMessage(msg.toLowerCase()),
        (percent) => setDownloadPercent(percent)
      );
      setDownloadPercent(null);

      if (result.needsAdmin) {
        setClientStatus("error");
        setClientStatusMessage("requiere admin");
        promptRunAsAdmin();
      } else if (result.ok) {
        setClientStatus("ready");
        setClientStatusMessage("archivos listos");
      } else {
        setClientStatus("error");
        setClientStatusMessage(result.message);
      }

      syncInFlight.current = false;
    },
    [promptRunAsAdmin]
  );

  useEffect(() => {
    if (!config || !gtaPath) {
      setClientStatus("missing_gta");
      setClientStatusMessage("pulsa instalar para descargar el juego");
      return;
    }
    runClientSync(gtaPath, config);
  }, [config, gtaPath, runClientSync]);

  const serverQuery = useServerQuery(
    config?.server.ip,
    config?.server.port,
    !!config
  );

  const persistGtaPath = async (selectedPath: string) => {
    const normalized = selectedPath.replace(/\\/g, "/");
    setGtaPath(normalized);
    setGTASAPath(normalized);
    await syncGtaPathToConfig(normalized);
  };

  const ensureManagedGtaInstall = useCallback(async (): Promise<{
    gtaPath: string;
    installedNow: boolean;
  } | null> => {
    if (!config) return null;

    let currentGtaPath = gtaPath || config.installation.gta_path || "";
    if (currentGtaPath) {
      const gtaExists = await invoke<boolean>("check_gta_installed", {
        path: currentGtaPath,
      });
      if (gtaExists) {
        return { gtaPath: currentGtaPath, installedNow: false };
      }
    }

    // No percent yet: the button says "Preparando" until the download starts.
    setDownloadPercent(null);
    setClientStatus("missing_gta");
    setInstallProgress("Elegí la carpeta de instalación…");

    const result = await installWarzoneGtaBase(
      config.downloads.gta_rar_url,
      (progress) => {
        setInstallProgress(progress.message);
        if (progress.phase === "downloading") {
          setDownloadPercent(progress.percent);
        } else if (
          progress.phase === "extracting" ||
          progress.phase === "done"
        ) {
          setDownloadPercent(100);
        }
      }
    );

    if (result.cancelled) {
      setInstallProgress("Instalacion cancelada");
      setDownloadPercent(null);
      return null;
    }

    if (!result.ok || !result.gtaPath) {
      setClientStatus("error");
      setClientStatusMessage(result.message);
      setInstallProgress(`Error: ${result.message}`);
      setDownloadPercent(null);
      return null;
    }

    await persistGtaPath(result.gtaPath);
    setDownloadPercent(null);
    setInstallProgress("Juego base listo. Sincronizando cliente...");
    return { gtaPath: result.gtaPath, installedNow: true };
  }, [config, gtaPath]);

  const handlePlay = useCallback(async () => {
    if (!config) return;

    if (updateRequired) {
      setInstallProgress("Actualizá el launcher para poder jugar (reabrilo)");
      setTimeout(() => setInstallProgress(""), 4000);
      return;
    }

    if (isDefaultPlayerName(nickName)) {
      setNamePromptVisible(true);
      return;
    }

    setScriptBlockMessage(null);

    try {
      setIsInstalling(true);
      setInstallProgress("Verificando instalacion...");
      setDownloadPercent(null);

      const install = await ensureManagedGtaInstall();
      if (!install) {
        setIsInstalling(false);
        setTimeout(() => setInstallProgress(""), 3500);
        return;
      }

      const { gtaPath: currentGtaPath, installedNow } = install;

      if (clientStatus !== "ready") {
        setInstallProgress("Sincronizando archivos...");
        const result = await syncWarzoneClientFiles(
          currentGtaPath,
          config,
          (msg) => setInstallProgress(msg),
          (percent) => setDownloadPercent(percent)
        );
        if (result.needsAdmin) {
          setIsInstalling(false);
          setInstallProgress("");
          setDownloadPercent(null);
          promptRunAsAdmin();
          return;
        }
        if (!result.ok) {
          setClientStatus("error");
          setInstallProgress(`Error: ${result.message}`);
          setTimeout(() => {
            setIsInstalling(false);
            setDownloadPercent(null);
          }, 5000);
          return;
        }
        setClientStatus("ready");
        setClientStatusMessage("archivos listos");

        // After a fresh base install, pause so the player confirms with JUGAR.
        if (installedNow) {
          setInstallProgress("Listo. Pulsa JUGAR para entrar");
          setIsInstalling(false);
          setDownloadPercent(null);
          return;
        }
      }

      setInstallProgress("Verificando scripts...");
      const scriptScan = await scanClientScripts(
        currentGtaPath,
        config.downloads.mods_updates_url,
        (msg) => setInstallProgress(msg)
      );
      if (!scriptScan.ok) {
        setIsInstalling(false);
        setInstallProgress("");
        setDownloadPercent(null);
        setScriptBlockMessage(
          formatScriptViolationDetail(scriptScan.violations)
        );
        return;
      }

      setInstallProgress("Preparando SA-MP 0.3.DL...");
      await deployWarzoneSampDll(currentGtaPath);

      setInstallProgress("Conectando al servidor...");

      const dllPath = await getWarzoneSampDllSourcePath();
      const gtaExe = `${currentGtaPath}/gta_sa.exe`;

      const ompFile = await path.join(currentGtaPath, "omp-client.dll");

      await invoke("connect_to_warzone_server", {
        name: nickName.trim(),
        gtaPath: gtaExe,
        dllPath,
        ompFile,
      });

      setInstallProgress("Iniciando juego...");
      setTimeout(() => {
        setIsInstalling(false);
        setInstallProgress("");
        setDownloadPercent(null);
      }, 2000);
    } catch (error: any) {
      console.error("failed to start game:", error);
      let errorMessage = error?.toString() || String(error) || "Unknown error";

      if (
        errorMessage.includes("need_admin") ||
        errorMessage.includes("Access denied")
      ) {
        setIsInstalling(false);
        setInstallProgress("");
        setDownloadPercent(null);
        promptRunAsAdmin();
        return;
      }

      setClientStatus("error");
      setInstallProgress(`Error: ${errorMessage}`);
      setTimeout(() => {
        setIsInstalling(false);
        setDownloadPercent(null);
      }, 8000);
    }
  }, [config, nickName, clientStatus, promptRunAsAdmin, ensureManagedGtaInstall, updateRequired]);

  const handleVerify = useCallback(async () => {
    if (!config || !gtaPath || isInstalling || syncInFlight.current) return;
    syncInFlight.current = true;
    setIsInstalling(true);
    setScriptBlockMessage(null);
    setClientStatus("checking");
    setInstallProgress("Verificando archivos...");
    setDownloadPercent(null);

    const result = await verifyAndRepairClientFiles(
      gtaPath,
      config,
      (msg) => {
        setInstallProgress(msg);
        setClientStatusMessage(msg.toLowerCase());
      },
      (percent) => setDownloadPercent(percent)
    );

    syncInFlight.current = false;
    setIsInstalling(false);
    setInstallProgress("");
    setDownloadPercent(null);

    if (result.needsAdmin) {
      setClientStatus("error");
      setClientStatusMessage("requiere admin");
      promptRunAsAdmin();
      return;
    }

    setClientStatus(result.ok ? "ready" : "error");
    setClientStatusMessage(result.ok ? "archivos listos" : result.message);

    const { showMessageBox, hideMessageBox } = useMessageBox.getState();
    let description: string;
    if (result.gtaRunning) {
      description = "El juego está abierto. Cerralo y volvé a verificar.";
    } else if (!result.ok) {
      description = `No se pudo reparar todo: ${result.message}`;
      if (result.repaired.length > 0) {
        description += `\n\nSe repararon: ${result.repaired.join(", ")}.`;
      }
    } else if (result.repaired.length > 0) {
      description = `Se repararon: ${result.repaired.join(", ")}.\n\nYa podés jugar.`;
    } else {
      description = "Todos los archivos están bien.";
    }
    showMessageBox({
      title: result.ok ? "Archivos verificados" : "Verificación",
      description,
      boxWidth: 420,
      buttons: [{ title: "Aceptar", onPress: hideMessageBox }],
    });
  }, [config, gtaPath, isInstalling, promptRunAsAdmin]);

  const discordUrl =
    serverQuery.discord || config?.social.discord || undefined;

  return (
    <View style={styles.container}>
      <Sidebar
        serverStatus={{
          online: serverQuery.online,
          players: serverQuery.players,
          maxPlayers: serverQuery.maxPlayers,
          playerList: serverQuery.playerList,
          queryError: serverQuery.queryError,
        }}
        serverAddress={
          config ? `${config.server.ip}:${config.server.port}` : undefined
        }
        playerName={nickName || "Jugador"}
        ping={serverQuery.ping}
        discordUrl={discordUrl}
        facebookUrl={config?.social.facebook}
        gtaPath={gtaPath || gtasaPath || config?.installation.gta_path}
        modsUrl={config?.downloads.mods_updates_url}
        clientStatus={clientStatus}
        onOpenInstall={() => useSettingsModal.getState().show()}
        onVerify={gtaPath && config ? handleVerify : undefined}
        verifying={isInstalling}
      />
      <NicknamePrompt
        visible={namePromptVisible}
        initialName={nickName}
        onDismiss={() => setNamePromptVisible(false)}
        onSave={(name) => {
          useSettings.getState().setNickName(name);
          setNamePromptVisible(false);
        }}
      />
      <MainArea
        onPlay={handlePlay}
        isInstalling={isInstalling}
        clientStatus={clientStatus}
        clientStatusMessage={clientStatusMessage}
        playStatus={installProgress}
        downloadPercent={downloadPercent}
        scriptBlockMessage={scriptBlockMessage}
        serverName={config?.server.name || serverQuery.hostname}
        gamemode={serverQuery.gamemode}
        serverOnline={serverQuery.online}
        players={serverQuery.players}
        ping={serverQuery.ping}
        playerName={nickName || "Jugador"}
      />
    </View>
  );
});

const styles = StyleSheet.create({
  container: {
    flex: 1,
    flexDirection: "row",
    width: "100%",
    height: "100%",
    backgroundColor: "#0a0c0a",
    overflow: "hidden",
  },
});

WarzoneLauncher.displayName = "WarzoneLauncher";

export default WarzoneLauncher;
