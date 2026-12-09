import { useEffect, useRef, useState, type ReactNode } from "react";
import { CefProvider, useCef } from "@shared/CefProvider";
import LoginTerminal from "@auth/pages/LoginTerminal";
import BackpackHUD from "@backpack/pages/BackpackHUD";
import ClassSelect from "@class/pages/ClassSelect";
import TopsPanel from "@tops/pages/TopsPanel";
import StatsPanel from "@stats/pages/StatsPanel";
import CallingCardSelect from "@callingcard/pages/CallingCardSelect";
import CallingCardToast from "@callingcard/pages/CallingCardToast";
import OdiTerminal from "@season/pages/OdiTerminal";
import CinematicOverlay from "@season/pages/CinematicOverlay";
import { bindOdiStore } from "@season/odiStore";
import PerksPanel from "@perks/pages/PerksPanel";
import ChatHud from "@chat/pages/ChatHud";
import { bindChatStore, useChat } from "@chat/chatStore";
import Hud from "@hud/pages/Hud";
import { bindHudStore, useHud } from "@hud/hudStore";

// ODI list/doc events can arrive before the terminal mounts.
bindOdiStore();
// Chat lines keep arriving while other views are up.
bindChatStore();
// The WZ HUD values keep arriving while a panel is up.
bindHudStore();

const DEMO_VIEW = import.meta.env.DEV ? new URLSearchParams(window.location.search).get("demo") : null;

type UiView =
  | "blank"
  | "idle"
  | "auth"
  | "backpack"
  | "class"
  | "tops"
  | "stats"
  | "callingcard"
  | "odi"
  | "cinematic"
  | "perks";

const PANEL_VIEWS: UiView[] = ["auth", "backpack", "class", "tops", "stats", "callingcard", "odi", "cinematic", "perks"];

/** Black frame after auth: clears login from the CEF framebuffer. */
function BlankFrame() {
  return (
    <div
      className="fixed inset-0"
      style={{ background: "#000000" }}
      aria-hidden
    />
  );
}

/** Transparent idle, pointer-events none so passive HUDs do not eat clicks. */
function IdleFrame() {
  return (
    <div
      className="pointer-events-none fixed inset-0"
      style={{ background: "transparent" }}
      aria-hidden
    />
  );
}

function Shell() {
  const { on, off, emit, isReady } = useCef();
  const [view, setView] = useState<UiView>(
    DEMO_VIEW === "odi" ? "odi" : DEMO_VIEW === "perks" ? "perks" : DEMO_VIEW === "chat" || DEMO_VIEW === "hud" ? "idle" : "blank"
  );
  const chat = useChat();
  const hud = useHud();
  const [cineTitle, setCineTitle] = useState("");
  const [backpackPayload, setBackpackPayload] = useState<string | null>(null);
  const [classPayload, setClassPayload] = useState<string | null>(null);
  const [topsPayload, setTopsPayload] = useState<string | null>(null);
  const [statsPayload, setStatsPayload] = useState<string | null>(null);
  const [callingCardPayload, setCallingCardPayload] = useState<string | null>(null);
  const [toastPayload, setToastPayload] = useState<string | null>(null);
  const [perksPayload, setPerksPayload] = useState<string | null>(null);
  const uiReadySent = useRef(false);
  const viewRef = useRef<UiView>("blank");
  viewRef.current = view;
  // ui:clear from the server: paint an empty transparent frame, then answer
  // ui:cleared so it hides the browser only after that frame reached omp-cef
  // (a hidden browser keeps its last texture, which flashed on the next Show).
  const pendingClear = useRef<string | null>(null);
  const [clearTick, setClearTick] = useState(0);

  useEffect(() => {
    const root = document.getElementById("root");
    if (!root) return;
    root.dataset.view = view;
  }, [view]);

  useEffect(() => {
    if (DEMO_VIEW !== "odi") return;
    void import("@season/odiDemo").then((m) => m.startOdiDemo());
  }, []);

  useEffect(() => {
    if (!["login", "register", "blocked", "pending"].includes(DEMO_VIEW ?? "")) return;
    void import("@auth/loginDemo").then((m) => m.startLoginDemo(DEMO_VIEW as "login" | "register" | "blocked" | "pending"));
  }, []);

  useEffect(() => {
    if (DEMO_VIEW !== "chat") return;
    void import("@chat/chatDemo").then((m) => m.startChatDemo());
  }, []);

  // Chat lives on the transparent frame: leave the black post-login frame for it.
  useEffect(() => {
    if (chat.enabled) setView((prev) => (prev === "blank" ? "idle" : prev));
  }, [chat.enabled]);

  useEffect(() => {
    if (DEMO_VIEW !== "hud") return;
    const variant = Number(new URLSearchParams(window.location.search).get("variant")) || 1;
    // ?toast=1: the "Te elimino" calling card over the HUD (dev preview).
    if (new URLSearchParams(window.location.search).get("toast")) setToastPayload("Andrew|[SS]|ss|c0574a|3923|warzone|3600000");
    void import("@hud/hudDemo").then((m) => m.startHudDemo((variant >= 1 && variant <= 3 ? variant : 1) as 1 | 2 | 3));
  }, []);

  // The HUD lives on the transparent frame too.
  useEffect(() => {
    if (hud.enabled) setView((prev) => (prev === "blank" ? "idle" : prev));
  }, [hud.enabled]);

  useEffect(() => {
    if (DEMO_VIEW !== "perks") return;
    void import("@perks/perksDemo").then((m) => setPerksPayload(m.PERKS_DEMO));
  }, []);

  useEffect(() => {
    if (!isReady || uiReadySent.current) return;
    uiReadySent.current = true;
    emit("ui:ready");
  }, [isReady, emit]);

  useEffect(() => {
    const gen = pendingClear.current;
    if (gen === null || view !== "idle") return;
    let second = 0;
    const first = window.requestAnimationFrame(() => {
      second = window.requestAnimationFrame(() => {
        if (pendingClear.current !== gen) return;
        pendingClear.current = null;
        emit("ui:cleared", gen);
      });
    });
    return () => {
      window.cancelAnimationFrame(first);
      if (second) window.cancelAnimationFrame(second);
    };
  }, [view, clearTick, emit]);

  useEffect(() => {
    const clearPanels = () => {
      setBackpackPayload(null);
      setClassPayload(null);
      setTopsPayload(null);
      setStatsPayload(null);
      setCallingCardPayload(null);
      setPerksPayload(null);
    };

    // Mount LoginTerminal only; auth:init payload is handled inside LoginTerminal
    // (same as pre-pp). Server shows the browser after auth:ready.
    const showAuth = () => {
      clearPanels();
      setToastPayload(null);
      setView("auth");
    };
    const showBackpack = (payload: unknown) => {
      setClassPayload(null);
      setTopsPayload(null);
      setStatsPayload(null);
      setCallingCardPayload(null);
      setToastPayload(null);
      setBackpackPayload(String(payload ?? ""));
      setView("backpack");
    };
    const showClass = (payload: unknown) => {
      setBackpackPayload(null);
      setTopsPayload(null);
      setStatsPayload(null);
      setCallingCardPayload(null);
      setToastPayload(null);
      setClassPayload(String(payload ?? ""));
      setView("class");
    };
    const showTops = (payload: unknown) => {
      setBackpackPayload(null);
      setClassPayload(null);
      setStatsPayload(null);
      setCallingCardPayload(null);
      setToastPayload(null);
      setTopsPayload(String(payload ?? ""));
      setView("tops");
    };
    const showStats = (payload: unknown) => {
      setBackpackPayload(null);
      setClassPayload(null);
      setTopsPayload(null);
      setCallingCardPayload(null);
      setToastPayload(null);
      setStatsPayload(String(payload ?? ""));
      setView("stats");
    };
    const showCallingCard = (payload: unknown) => {
      setBackpackPayload(null);
      setClassPayload(null);
      setTopsPayload(null);
      setStatsPayload(null);
      setToastPayload(null);
      setCallingCardPayload(String(payload ?? ""));
      setView("callingcard");
    };
    const showPerks = (payload: unknown) => {
      const next = String(payload ?? "");
      if (viewRef.current === "perks") {
        setPerksPayload(next);
        return;
      }
      clearPanels();
      setToastPayload(null);
      setPerksPayload(next);
      setView("perks");
    };
    const showOdi = () => {
      clearPanels();
      setToastPayload(null);
      setView("odi");
    };
    const hideOdi = () => {
      setView((prev) => (prev === "odi" ? "idle" : prev));
    };
    const showCinematic = (title: unknown) => {
      clearPanels();
      setToastPayload(null);
      setCineTitle(String(title ?? ""));
      setView("cinematic");
    };
    const hideCinematic = () => {
      setView((prev) => (prev === "cinematic" ? "idle" : prev));
    };
    const showToast = (payload: unknown) => {
      if (PANEL_VIEWS.includes(viewRef.current)) {
        return;
      }
      setToastPayload(String(payload ?? ""));
      setView((prev) => (prev === "blank" ? "idle" : prev));
    };
    const hideToast = () => setToastPayload(null);
    // LoginTerminal prints "acceso concedido" and powers the tube off first; the
    // server waits CefAuth_HideAfterBlank (1500ms) before hiding the browser.
    // If another view (class select) opens meanwhile, keep it.
    const hideAuth = () => {
      window.setTimeout(() => {
        setView((prev) => {
          if (prev !== "auth") return prev;
          clearPanels();
          setToastPayload(null);
          return "blank";
        });
      }, 700);
    };
    const hideHud = () => {
      // Switch to transparent idle before unmount so the next Show is not a stale frame.
      clearPanels();
      setView("idle");
    };
    const clearForHide = (gen: unknown) => {
      clearPanels();
      setToastPayload(null);
      pendingClear.current = String(gen ?? "");
      setView("idle");
      setClearTick((t) => t + 1);
    };

    on("ui:clear", clearForHide);
    on("auth:init", showAuth);
    on("auth:close", hideAuth);
    on("backpack:init", showBackpack);
    on("backpack:close", hideHud);
    on("class:init", showClass);
    on("class:close", hideHud);
    on("tops:init", showTops);
    on("tops:close", hideHud);
    on("stats:init", showStats);
    on("stats:close", hideHud);
    on("callingcard:menu", showCallingCard);
    on("callingcard:close", hideHud);
    on("callingcard:show", showToast);
    on("callingcard:toastclose", hideToast);
    on("perks:menu", showPerks);
    on("perks:close", hideHud);
    on("odi:open", showOdi);
    on("odi:close", hideOdi);
    on("cine:start", showCinematic);
    on("cine:end", hideCinematic);

    return () => {
      off("ui:clear", clearForHide);
      off("perks:menu", showPerks);
      off("perks:close", hideHud);
      off("odi:open", showOdi);
      off("odi:close", hideOdi);
      off("cine:start", showCinematic);
      off("cine:end", hideCinematic);
      off("auth:init", showAuth);
      off("auth:close", hideAuth);
      off("backpack:init", showBackpack);
      off("backpack:close", hideHud);
      off("class:init", showClass);
      off("class:close", hideHud);
      off("tops:init", showTops);
      off("tops:close", hideHud);
      off("stats:init", showStats);
      off("stats:close", hideHud);
      off("callingcard:menu", showCallingCard);
      off("callingcard:close", hideHud);
      off("callingcard:show", showToast);
      off("callingcard:toastclose", hideToast);
    };
  }, [on, off, isReady]);

  let main: ReactNode;
  if (view === "auth") main = <LoginTerminal />;
  else if (view === "backpack") main = <BackpackHUD initialPayload={backpackPayload} />;
  else if (view === "class") main = <ClassSelect initialPayload={classPayload} />;
  else if (view === "tops") main = <TopsPanel initialPayload={topsPayload} />;
  else if (view === "stats") main = <StatsPanel initialPayload={statsPayload} />;
  else if (view === "callingcard") main = <CallingCardSelect initialPayload={callingCardPayload} />;
  else if (view === "odi")
    main = (
      <OdiTerminal
        onClose={() => {
          emit("odi:close");
          setView((prev) => (prev === "odi" ? "idle" : prev));
        }}
      />
    );
  else if (view === "cinematic") main = <CinematicOverlay title={cineTitle} />;
  else if (view === "perks") main = <PerksPanel initialPayload={perksPayload} />;
  else if (view === "blank") main = <BlankFrame />;
  else main = <IdleFrame />;

  const showToastOverlay = !!toastPayload && !PANEL_VIEWS.includes(view);
  // Chat only over the game itself; panels and full-screen views hide it (lines keep coming in).
  const showChat = chat.enabled && (view === "idle" || view === "backpack");

  return (
    <>
      {DEMO_VIEW === "chat" || DEMO_VIEW === "hud" ? (
        <div
          className="fixed inset-0 -z-10"
          style={{
            backgroundImage: DEMO_VIEW === "hud" ? "url(/prototypes/hud-bg-clean.png)" : "url(/prototypes/chat-bg.webp)",
            backgroundSize: DEMO_VIEW === "hud" ? "cover" : "auto 125%",
            backgroundPosition: DEMO_VIEW === "hud" ? "center" : "center bottom",
          }}
          aria-hidden
        />
      ) : null}
      {main}
      {showChat ? <ChatHud /> : null}
      {/* The kill card ("Te elimino") takes the bottom centre where the HUD strip lives, and the player
          is dead then anyway: the HUD steps aside while the card is up. */}
      {hud.enabled && !showToastOverlay && (view === "idle" || view === "backpack") ? <Hud /> : null}
      {showToastOverlay && toastPayload ? <CallingCardToast payload={toastPayload} /> : null}
    </>
  );
}

export default function App() {
  return (
    <CefProvider>
      <Shell />
    </CefProvider>
  );
}
