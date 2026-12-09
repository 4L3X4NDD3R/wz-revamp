import { fs, invoke, path } from "@tauri-apps/api";
import { FileEntry } from "@tauri-apps/api/fs";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { StyleSheet, View, Image } from "react-native";
import { download } from "tauri-plugin-upload-api";
import { getUpdateInfo } from "../../api/apis";
import Text from "../../components/Text";
import { validFileChecksums } from "../../constants/app";
import { images } from "../../constants/images";
import { changeLanguage } from "../../locales";
import { UpdateInfo, useAppState } from "../../states/app";
import { useGenericPersistentState } from "../../states/genericStates";
import { formatBytes } from "../../utils/helpers";
import { Log } from "../../utils/logger";
import { sc } from "../../utils/sizeScaler";
import { WZ } from "../WarzoneLauncher/theme";

interface LoadingScreenProps {
  onEnd: () => void;
}

interface DownloadProgress {
  size: number;
  total: number;
  percent: number;
}

enum LoadingStage {
  INITIALIZING = "INITIALIZING",
  VALIDATING_FILES = "VALIDATING_FILES",
  DOWNLOADING_SAMP = "DOWNLOADING_SAMP",
  DOWNLOADING_OMP = "DOWNLOADING_OMP",
  EXTRACTING = "EXTRACTING",
  COMPLETE = "COMPLETE",
}

const INITIAL_DOWNLOAD_STATE: DownloadProgress = {
  size: 0,
  total: 0,
  percent: 0,
};

// Reqwest has no timeout. Without this, a stalled first connection stays on 0/0 forever.
const DOWNLOAD_STALL_MS = 60000;

const LOADER_SIZE = 88;
const LOGO_SIZE = 52;
const LOGO_OFFSET = (LOADER_SIZE - LOGO_SIZE) / 2;

const LoadingScreen = ({ onEnd }: LoadingScreenProps) => {
  const { language } = useGenericPersistentState();
  const [loadingStage, setLoadingStage] = useState<LoadingStage>(
    LoadingStage.INITIALIZING
  );
  const [downloadInfo, setDownloadInfo] = useState<DownloadProgress>(
    INITIAL_DOWNLOAD_STATE
  );
  const [currentTask, setCurrentTask] = useState("Preparando el launcher...");
  const [customLoadingImage, setCustomLoadingImage] = useState<string | null>(null);
  const downloadedSize = useRef(0);
  const abortController = useRef<AbortController | null>(null);

  useEffect(() => {
    // Use changeLanguage to ensure translations are loaded
    if (language) {
      changeLanguage(language as any);
    }
  }, [language]);

  useEffect(() => {
    const loadCustomImage = async () => {
      try {
        const config = await invoke<any>("get_launcher_config");
        if (config?.ui?.loading_image_path) {
          setCustomLoadingImage(config.ui.loading_image_path);
        }
      } catch (error) {
        Log.debug("could not load custom loading image config:", error);
      }
    };

    loadCustomImage();
  }, []);

  useEffect(() => {
    const initializeApp = async () => {
      try {
        setLoadingStage(LoadingStage.VALIDATING_FILES);
        setCurrentTask("Validando recursos...");
        await validateResources();
      } catch (error) {
        Log.error("Failed to initialize app:", error);
        setCurrentTask("No se pudo iniciar. Reinicia la aplicacion.");
      }
    };

    initializeApp();

    return () => {
      abortController.current?.abort();
    };
  }, []);

  const finishLoading = useCallback(
    async (delay: number = 1000) => {
      setLoadingStage(LoadingStage.COMPLETE);
      setCurrentTask("Listo para jugar");

      try {
        const config = await invoke<any>("get_launcher_config");
        const gtaPath = config?.installation?.gta_path;
        if (gtaPath) {
          const dir = await path.appLocalDataDir();
          const ompSource = await path.join(dir, "omp", "omp-client.dll");
          const ompDest = await path.join(gtaPath, "omp-client.dll");
          if (await fs.exists(ompSource)) {
            await fs.copyFile(ompSource, ompDest);
          }
        }
      } catch {
        // optional omp sync
      }

      setTimeout(() => {
        try {
          onEnd();
        } catch (error) {
          Log.error("Error calling onEnd:", error);
          onEnd();
        }
      }, Math.max(delay, 500));
    },
    [onEnd]
  );

  const resetDownloadState = useCallback(() => {
    downloadedSize.current = 0;
    setDownloadInfo(INITIAL_DOWNLOAD_STATE);
  }, []);

  const updateDownloadProgress = useCallback(
    (progress: number, total: number) => {
      downloadedSize.current += progress;
      const percent = total > 0 ? (downloadedSize.current * 100) / total : 0;
      setDownloadInfo({
        size: downloadedSize.current,
        total,
        percent: Math.min(percent, 100),
      });
    },
    []
  );

  // Progress events are easy to miss: the plugin registers its listener without awaiting it,
  // and a failed request never reached this screen's promise. Wait for the download itself.
  const runDownload = useCallback(
    (url: string, destination: string) => {
      return new Promise<void>((resolve, reject) => {
        let settled = false;
        let stallTimer = 0;

        const settle = (error?: unknown) => {
          if (settled) return;
          settled = true;
          window.clearTimeout(stallTimer);
          if (error) reject(error);
          else resolve();
        };

        const armStallTimer = () => {
          window.clearTimeout(stallTimer);
          stallTimer = window.setTimeout(() => {
            settle(new Error("download stalled"));
          }, DOWNLOAD_STALL_MS);
        };

        armStallTimer();

        download(url, destination, (progress, total) => {
          if (settled) return;
          if (abortController.current?.signal.aborted) {
            settle(new Error("Download aborted"));
            return;
          }

          armStallTimer();
          // Chunk size is a delta. Ignore a 0/0 tick so an empty total cannot finish early.
          if (progress > 0) updateDownloadProgress(progress, total);
        })
          .then(() => settle())
          .catch((error) => settle(error));
      });
    },
    [updateDownloadProgress]
  );

  const downloadWithRetry = useCallback(
    async (url: string, destination: string) => {
      try {
        await runDownload(url, destination);
      } catch (error) {
        if (error instanceof Error && error.message === "download stalled") {
          throw error;
        }
        Log.error("download failed, retrying once:", error);
        setCurrentTask("Reintentando descarga...");
        resetDownloadState();
        await runDownload(url, destination);
      }
    },
    [resetDownloadState, runDownload]
  );

  const downloadSAMPFiles = useCallback(
    async (sampPath: string) => {
      const archive = await path.join(sampPath, "samp_clients.7z");

      try {
        setLoadingStage(LoadingStage.DOWNLOADING_SAMP);
        setCurrentTask("Descargando archivos SA-MP...");
        resetDownloadState();

        abortController.current = new AbortController();
        await downloadWithRetry(
          "https://assets.open.mp/samp_clients.7z",
          archive
        );

        setLoadingStage(LoadingStage.EXTRACTING);
        setCurrentTask("Extrayendo archivos...");
        await invoke("extract_7z", {
          path: archive,
          outputPath: sampPath,
        });

        resetDownloadState();
        await processFileChecksums(false);
      } catch (error) {
        Log.error("SAMP files download failed:", error);
        setCurrentTask(
          "No se pudieron descargar los archivos SA-MP. Revisa tu conexion y vuelve a abrir el launcher."
        );
        throw error;
      }
    },
    [downloadWithRetry, resetDownloadState]
  );

  const downloadOmpFile = useCallback(
    async (ompFile: string, link: string) => {
      try {
        setLoadingStage(LoadingStage.DOWNLOADING_OMP);
        setCurrentTask("Descargando cliente open.mp...");
        resetDownloadState();

        abortController.current = new AbortController();
        await downloadWithRetry(link, ompFile);

        resetDownloadState();
        await processFileChecksums(false);
      } catch (error) {
        Log.error("OMP file download failed:", error);
        setCurrentTask(
          "No se pudo descargar el cliente open.mp. Revisa tu conexion y vuelve a abrir el launcher."
        );
        throw error;
      }
    },
    [downloadWithRetry, resetDownloadState]
  );

  const collectFiles = useCallback(
    (parent: FileEntry, list: string[]): void => {
      if (parent.children?.length) {
        parent.children.forEach((file) => collectFiles(file, list));
      } else {
        list.push(parent.path);
      }
    },
    []
  );

  const validateFileChecksums = useCallback(
    async (checksums: string[]): Promise<boolean[]> => {
      const validationPromises: Promise<boolean>[] = [];

      // Iterate through the Map entries
      for (const [_, resourceInfo] of validFileChecksums.entries()) {
        const validationPromise = (async () => {
          try {
            const expectedPath = await path.join(
              resourceInfo.path,
              resourceInfo.name
            );
            const userFile = checksums.find((checksum) =>
              checksum.includes(expectedPath)
            );

            if (!userFile) {
              Log.warn(`File not found: ${resourceInfo.name}`);
              return false;
            }

            const [, hash] = userFile.split("|");
            if (!hash || hash !== resourceInfo.checksum) {
              Log.warn(
                `Checksum mismatch for ${resourceInfo.name}. Expected: ${resourceInfo.checksum}, Got: ${hash}`
              );
              return false;
            }

            Log.info(`Validation successful: ${resourceInfo.name}`);
            return true;
          } catch (error) {
            Log.error(`Error validating ${resourceInfo.name}:`, error);
            return false;
          }
        })();

        validationPromises.push(validationPromise);
      }

      return Promise.all(validationPromises);
    },
    []
  );

  const processOmpPluginVerification =
    useCallback(async (): Promise<boolean> => {
      try {
        setCurrentTask("Verifying OMP plugin...");

        const currentUpdateInfo = useAppState.getState().updateInfo;
        let updateInfo: UpdateInfo;

        if (!currentUpdateInfo) {
          // Add timeout to prevent hanging
          const updateInfoPromise = getUpdateInfo();
          const timeoutPromise = new Promise<{ success: boolean; data: null }>((resolve) => {
            setTimeout(() => resolve({ success: false, data: null }), 5000); // 5 second timeout
          });
          
          const response = await Promise.race([updateInfoPromise, timeoutPromise]);
          if (!response.success || !response.data) {
            Log.warn("Failed to get update info or timeout - continuing without OMP verification");
            return true; // Continue without OMP plugin
          }

          const versionInfo =
            response.data.versions[useAppState.getState().version];

          if (versionInfo) {
            response.data.download = versionInfo.download;
            response.data.ompPluginChecksum = versionInfo.ompPluginChecksum;
            response.data.ompPluginDownload = versionInfo.ompPluginDownload;
          } else {
            const info = response.data.versions[response.data.version];
            if (info) {
              response.data.download = info.download;
              response.data.ompPluginChecksum = info.ompPluginChecksum;
              response.data.ompPluginDownload = info.ompPluginDownload;
            }
          }

          updateInfo = response.data;
          useAppState.getState().setUpdateInfo(updateInfo);
        } else {
          updateInfo = currentUpdateInfo;
        }

        const dir = await path.appLocalDataDir();
        const ompFolder = await path.join(dir, "omp");
        const ompFile = await path.join(ompFolder, "omp-client.dll");

        // Ensure OMP folder exists
        if (!(await fs.exists(ompFolder))) {
          await fs.createDir(ompFolder, { recursive: true });
        }

        // Check if OMP file exists and is valid
        if (await fs.exists(ompFile)) {
          const checksums: string[] = await invoke("get_checksum_of_files", {
            list: [ompFile],
          });

          if (checksums.length > 0) {
            const [, fileHash] = checksums[0].split("|");
            if (fileHash === updateInfo.ompPluginChecksum) {
              Log.info("OMP plugin is up to date");
              return true;
            }
          }
        }

        // Download OMP file if missing or outdated
        Log.info("Downloading OMP plugin...");
        await downloadOmpFile(ompFile, updateInfo.ompPluginDownload);
        return false; // Indicates we downloaded, need to continue processing
      } catch (error) {
        Log.error("OMP plugin verification failed:", error);
        // Always return true to continue - don't block the launcher
        return true; // Continue without OMP plugin
      }
    }, [downloadOmpFile]);

  const processFileChecksums = useCallback(
    async (isInitialLoad = true) => {
      try {
        setCurrentTask("Validating file checksums...");

        const dir = await path.appLocalDataDir();
        const sampPath = await path.join(dir, "samp");

        if (!(await fs.exists(sampPath))) {
          Log.info("SAMP directory does not exist");
          await downloadSAMPFiles(sampPath);
          return;
        }

        const files = await fs.readDir(sampPath, { recursive: true });
        const fileList: string[] = [];
        files.forEach((file) => collectFiles(file, fileList));

        if (fileList.length === 0) {
          Log.info("No files found in SAMP directory");
          await downloadSAMPFiles(sampPath);
          return;
        }

        const fileChecksums: any = await invoke("get_checksum_of_files", {
          list: fileList,
        });

        const checksums: string[] = fileChecksums;

        const validationResults = await validateFileChecksums(checksums);

        if (validationResults.includes(false)) {
          Log.info("File validation failed, re-downloading SAMP files");
          await fs.removeDir(sampPath, { recursive: true });
          await fs.createDir(sampPath, { recursive: true });
          await downloadSAMPFiles(sampPath);
          return;
        }

        Log.info("File validation successful");
        const ompVerificationComplete = await processOmpPluginVerification();

        if (ompVerificationComplete) {
          finishLoading(isInitialLoad ? 1000 : 1);
        }
      } catch (error: any) {
        Log.error("File checksum processing failed:", error);
        invoke("log", {
          msg: "File checksum processing failed: " + error.toString(),
        });
        setCurrentTask(
          "File validation failed. Please restart the application."
        );
      }
    },
    [
      collectFiles,
      validateFileChecksums,
      downloadSAMPFiles,
      processOmpPluginVerification,
      finishLoading,
    ]
  );

  const validateResources = useCallback(async () => {
    try {
      const dir = await path.appLocalDataDir();
      const sampPath = await path.join(dir, "samp");

      // Check if SAMP directory exists
      if (!(await fs.exists(sampPath))) {
        Log.info("Creating SAMP directory");
        await fs.createDir(sampPath, { recursive: true });
        await downloadSAMPFiles(sampPath);
        return;
      }

      // Check if archive exists and is valid
      const archive = await path.join(sampPath, "samp_clients.7z");
      if (await fs.exists(archive)) {
        try {
          const checksums: string[] = await invoke("get_checksum_of_files", {
            list: [archive],
          });

          if (checksums.length > 0) {
            const resource = validFileChecksums.get("samp_clients.7z");
            const [, fileHash] = checksums[0].split("|");

            if (resource && resource.checksum === fileHash) {
              Log.info("Archive checksum valid, processing files");
              await processFileChecksums();
              return;
            }
          }
        } catch (error) {
          Log.error("Error checking archive:", error);
        }
      }

      // Archive doesn't exist or is invalid, download it
      Log.info("Archive missing or invalid, downloading");
      await downloadSAMPFiles(sampPath);
    } catch (error) {
      Log.error("Resource validation failed:", error);
      setCurrentTask(
        "Resource validation failed. Please restart the application."
      );
    }
  }, [downloadSAMPFiles, processFileChecksums]);

  const dynamicStyles = useMemo(
    () => ({
      appView: {
        backgroundColor: WZ.bg,
      },
      progressBarContainer: {
        backgroundColor: WZ.progressTrack,
      },
      progressBarFill: {
        width: `${downloadInfo.percent}%`,
        backgroundColor: WZ.accentLight,
      },
    }),
    [downloadInfo.percent]
  );

  const progressBar = useMemo(() => {
    return (
      <>
        <View
          style={[
            styles.progressBarContainer,
            dynamicStyles.progressBarContainer,
          ]}
        >
          <View
            // @ts-ignore
            style={[styles.progressBarFill, dynamicStyles.progressBarFill]}
          />
        </View>
        <Text semibold color={WZ.text} style={styles.progressText}>
          {formatBytes(downloadInfo.size, 2)}/
          {formatBytes(downloadInfo.total, 2)}
        </Text>
      </>
    );
  }, [
    downloadInfo,
    dynamicStyles.progressBarContainer,
    dynamicStyles.progressBarFill,
  ]);

  return (
    <View style={[styles.app, { padding: 4 }]}>
      <View style={[styles.appView, dynamicStyles.appView]}>
        <View style={styles.loaderContainer}>
          <div
            className="loader-warzone"
            // @ts-ignore
            style={styles.loader}
          >
            <span></span>
            <span></span>
            <span></span>
            <span></span>
          </div>
          {customLoadingImage ? (
            <Image
              source={{ uri: customLoadingImage }}
              style={[
                styles.logo as object,
                {
                  width: sc(LOGO_SIZE),
                  height: sc(LOGO_SIZE),
                  top: sc(LOGO_OFFSET),
                  left: sc(LOGO_OFFSET),
                  borderRadius: sc(LOGO_SIZE / 2),
                },
              ]}
              resizeMode="cover"
            />
          ) : (
            <img
              src={`/${images.warzoneLogo}`}
              alt="Warzone Launcher"
              // @ts-ignore
              style={{
                ...styles.logoImg,
                width: sc(LOGO_SIZE),
                height: sc(LOGO_SIZE),
                top: sc(LOGO_OFFSET),
                left: sc(LOGO_OFFSET),
                borderRadius: sc(LOGO_SIZE / 2),
              }}
            />
          )}
        </View>
        <Text semibold size={3} color={WZ.text}>
          {currentTask}
        </Text>
        <View style={styles.spacer} />
        {(loadingStage === LoadingStage.DOWNLOADING_SAMP ||
          loadingStage === LoadingStage.DOWNLOADING_OMP) && (
          <>
            <Text
              semibold
              color={WZ.text}
              style={styles.downloadingText}
            >
              {loadingStage === LoadingStage.DOWNLOADING_SAMP
                ? "Descargando archivos SA-MP:"
                : "Descargando cliente open.mp:"}
            </Text>
            {progressBar}
          </>
        )}
      </View>
      {/*  @ts-ignore */}
      <div data-tauri-drag-region style={styles.dragRegion} />
    </View>
  );
};

const styles = StyleSheet.create({
  app: {
    // @ts-ignore
    height: "100vh",
    // @ts-ignore
    width: "100vw",
  },
  appView: {
    height: "100%",
    width: "100%",
    overflow: "hidden",
    shadowColor: "#000",
    shadowOffset: {
      width: 0,
      height: 0,
    },
    shadowOpacity: 0.6,
    shadowRadius: 4.65,
    borderRadius: sc(10),
    paddingTop: sc(40),
    paddingBottom: sc(30),
    paddingHorizontal: sc(30),
    alignItems: "center",
  },
  loaderContainer: {
    position: "relative",
    width: sc(LOADER_SIZE),
    height: sc(LOADER_SIZE),
    marginBottom: sc(24),
  },
  loader: {
    width: sc(LOADER_SIZE),
    height: sc(LOADER_SIZE),
  },
  logo: {
    position: "absolute",
  },
  logoImg: {
    position: "absolute",
    objectFit: "cover",
  },
  spacer: {
    flex: 1,
  },
  downloadingText: {
    textAlign: "left",
    width: "100%",
    fontSize: sc(15),
    marginBottom: sc(2),
  },
  progressBarContainer: {
    width: "100%",
    height: sc(20),
    borderRadius: 100,
    overflow: "hidden",
    shadowColor: "#000",
    shadowOffset: {
      width: 0,
      height: 0,
    },
    shadowOpacity: 0.85,
    shadowRadius: 1.84,
  },
  progressBarFill: {
    height: "100%",
  },
  progressText: {
    textAlign: "left",
    width: "100%",
    fontSize: sc(12),
  },
  dragRegion: {
    position: "absolute",
    top: 0,
    left: 0,
    height: "100%",
    width: "100%",
  },
});

export default LoadingScreen;
