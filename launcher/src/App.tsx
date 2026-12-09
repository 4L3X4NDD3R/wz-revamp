import { invoke } from "@tauri-apps/api";
import { getVersion } from "@tauri-apps/api/app";
import {
  appWindow,
  LogicalSize,
  type PhysicalSize,
} from "@tauri-apps/api/window";
import {
  lazy,
  memo,
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import { StyleSheet, View } from "react-native";
import {
  DEBUG_MODE,
  IN_GAME,
  IN_GAME_PROCESS_ID,
  IN_GAME_SPLASH,
  OMP_STUB,
} from "./constants/app";
import InGameSplash from "./containers/InGameSplash";
import LoadingScreen from "./containers/LoadingScreen";
import WindowTitleBar from "./containers/WindowTitleBar";
import i18n, { changeLanguage } from "./locales";
import { useAppState } from "./states/app";
import { useGenericPersistentState } from "./states/genericStates";
import { useTheme } from "./states/theme";
import { throttle } from "./utils/debounce";
import { checkIfProcessAlive } from "./utils/helpers";
import PerformanceMonitor from "./utils/performance";

// Lazy load heavy components for better initial load time
const WarzoneLauncher = lazy(() => import("./containers/WarzoneLauncher"));
const AddThirdPartyServerModal = lazy(
  () => import("./containers/AddThirdPartyServer")
);
const ExternalServerHandler = lazy(
  () => import("./containers/ExternalServerHandler")
);
const JoinServerPrompt = lazy(() => import("./containers/JoinServerPrompt"));
const MessageBox = lazy(() => import("./containers/MessageBox"));
const Notification = lazy(() => import("./containers/Notification"));
const ContextMenu = lazy(() => import("./containers/ServerContextMenu"));
const SettingsModal = lazy(() => import("./containers/Settings"));

const MAIN_WINDOW_WIDTH = 1000;
const MAIN_WINDOW_HEIGHT = 700;

const App = memo(() => {
  const [loading, setLoading] = useState(!IN_GAME);
  const [maximized, setMaximized] = useState(false);
  const { theme } = useTheme();
  const { language } = useGenericPersistentState();
  const windowSize = useRef<PhysicalSize>();
  const mainWindowSize = useRef<LogicalSize>();
  const processCheckInterval = useRef<NodeJS.Timeout>();

  const windowResizeListener = useCallback(
    throttle(async ({ payload }: { payload: PhysicalSize }) => {
      const endTimer = PerformanceMonitor.time("window-resize");

      try {
        const hasChanged =
          payload.width !== windowSize.current?.width ||
          payload.height !== windowSize.current?.height;

        if (hasChanged) {
          const isMaximized = await appWindow.isMaximized();
          setMaximized(isMaximized);
          windowSize.current = payload;
        }
      } finally {
        endTimer();
      }
    }, 100), // Increased throttle delay for better performance
    []
  );

  const initializeApp = useCallback(async () => {
    const endTimer = PerformanceMonitor.time("app-initialization");

    try {
      // Don't capture the current size to restore later: if the page reloads
      // while the loading screen is up (e.g. Vite's first dev reload), the
      // window is already 250x300 and we'd "restore" to that. Always go back
      // to the configured main size instead (tauri.conf.json: 1000x700).
      mainWindowSize.current = new LogicalSize(MAIN_WINDOW_WIDTH, MAIN_WINDOW_HEIGHT);

      // Set window attributes for loading screen
      await Promise.all([
        appWindow.setSize(new LogicalSize(250, 300)),
        appWindow.setResizable(false),
        appWindow.center(),
      ]);
    } finally {
      endTimer();
    }
  }, []);

  useEffect(() => {
    getVersion()
      .then((v) => useAppState.getState().setNativeAppVersionValue(v))
      .catch(() => {});
  }, []);

  const languageInitialized = useRef(false);

  useEffect(() => {
    // Initialize language on mount and when it changes
    const initLanguage = async () => {
      try {
        // Get language from persistent state or use default
        const currentLang = language || useGenericPersistentState.getState().language || "es";
        
        // Only change if not already initialized or if language actually changed
        const currentI18nLang = i18n.language || i18n.resolvedLanguage;
        if (!languageInitialized.current || currentI18nLang !== currentLang) {
          await changeLanguage(currentLang as any);
          languageInitialized.current = true;
        }
      } catch (error) {
        console.error("Failed to initialize language:", error);
        // Fallback to default
        if (!languageInitialized.current) {
          await changeLanguage("es" as any);
          languageInitialized.current = true;
        }
      }
    };
    initLanguage();
  }, [language]);

  useEffect(() => {
    if (!loading) {
      const targetSize =
        mainWindowSize.current ||
        new LogicalSize(MAIN_WINDOW_WIDTH, MAIN_WINDOW_HEIGHT);

      Promise.all([
        appWindow.setResizable(true),
        appWindow.setSize(targetSize),
      ]);

      if (!IN_GAME) {
        appWindow.center();
      }
    }
  }, [loading]);

  useEffect(() => {
    let killResizeListener: (() => void) | null = null;

    const setupListeners = async () => {
      // Optimize context menu handler
      if (!DEBUG_MODE) {
        const handleContextMenu = (event: Event) => {
          event.preventDefault();
        };
        document.addEventListener("contextmenu", handleContextMenu, {
          passive: false,
        });
      }

      killResizeListener = await appWindow.onResized(windowResizeListener);
    };

    const setupGameMonitoring = () => {
      if (IN_GAME) {
        processCheckInterval.current = setInterval(async () => {
          try {
            const isAlive = await checkIfProcessAlive(IN_GAME_PROCESS_ID);
            if (!isAlive) {
              await invoke("dismiss_warzone_splash_command", {
                pid: IN_GAME_PROCESS_ID,
              });
              setTimeout(() => appWindow.close(), 300);
            }
          } catch (error) {
            console.error("Game process check failed:", error);
          }
        }, 1000);
      }
    };

    setupListeners();
    initializeApp();
    setupGameMonitoring();

    return () => {
      killResizeListener?.();
      if (processCheckInterval.current) {
        clearInterval(processCheckInterval.current);
      }
    };
  }, [windowResizeListener, initializeApp]);

  const handleLoadingEnd = useCallback(async () => {
    const endTimer = PerformanceMonitor.time("loading-end");
    setLoading(false);
    endTimer();
  }, []);

  const appStyle = useMemo(
    () => [styles.app, { padding: maximized || IN_GAME ? 0 : 4 }],
    [maximized]
  );

  const appViewStyle = useMemo(
    () => [
      styles.appView,
      {
        borderRadius: maximized ? 10 : 10,
        backgroundColor: theme.secondary,
      },
    ],
    [maximized, theme.secondary]
  );

  if (OMP_STUB) {
    return null;
  }

  if (IN_GAME && IN_GAME_SPLASH) {
    return <InGameSplash />;
  }

  if (loading) {
    return <LoadingScreen onEnd={handleLoadingEnd} />;
  }

  return (
    <View style={appStyle} key={language}>
      <View style={appViewStyle}>
        <WindowTitleBar />
        <View style={styles.appBody}>
          <WarzoneLauncher />
          <ContextMenu />
          <JoinServerPrompt />
          <SettingsModal />
          <AddThirdPartyServerModal />
          <ExternalServerHandler />
          <Notification />
          <MessageBox />
        </View>
      </View>
    </View>
  );
});

App.displayName = "App";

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
  },
  appBody: {
    flex: 1,
    width: "100%",
    paddingHorizontal: 0,
    paddingBottom: 0,
  },
});

export default App;
