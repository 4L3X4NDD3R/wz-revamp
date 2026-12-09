import { useEffect, useRef, useState } from "react";
import { useCef } from "@shared/CefProvider";

interface BackpackState {
  medkits: number;
  ammo: number;
  plates: number;
}

function parsePayload(raw: string): BackpackState {
  const [m = "0", a = "0", p = "0"] = raw.split("|");
  return {
    medkits: parseInt(m, 10) || 0,
    ammo: parseInt(a, 10) || 0,
    plates: parseInt(p, 10) || 0,
  };
}

const DEV_MOCK = import.meta.env.DEV;

type ItemKey = "medkit" | "ammo" | "plates";

interface BannerData {
  item: ItemKey;
  duration: number;
  id: number;
}

const BANNER_MSG: Record<ItemKey, { title: string; sub: string }> = {
  medkit: { title: "Usando botiquín", sub: "No te muevas hasta que termine" },
  ammo: { title: "Munición recargada", sub: "Tus armas están llenas" },
  plates: { title: "Colocando placa", sub: "No te muevas hasta que termine" },
};

// Item accents from the shared palette (red / amber / green).
const COLOR = {
  medkit: { text: "#c0574a" },
  ammo: { text: "#d6a34a" },
  plates: { text: "#8fae5f" },
} as const;

const MedkitIcon = ({ color }: { color: string }) => (
  <svg width="26" height="26" viewBox="0 0 26 26" fill="none" aria-hidden>
    <rect x="10" y="3" width="6" height="20" rx="1.5" fill={color} />
    <rect x="3" y="10" width="20" height="6" rx="1.5" fill={color} />
  </svg>
);

const AmmoIcon = ({ color }: { color: string }) => (
  <svg width="26" height="26" viewBox="0 0 26 26" fill="none" aria-hidden>
    <rect x="5" y="5" width="5" height="14" rx="2.5" fill={color} />
    <rect x="4" y="18" width="7" height="3" rx="0.8" fill={color} />
    <rect x="13" y="7" width="5" height="14" rx="2.5" fill={color} opacity="0.55" />
    <rect x="12" y="20" width="7" height="3" rx="0.8" fill={color} opacity="0.55" />
  </svg>
);

const PlatesIcon = ({ color }: { color: string }) => (
  <svg width="26" height="26" viewBox="0 0 26 26" fill="none" aria-hidden>
    <path
      d="M13 2L4 6.5v8.2c0 4.8 3.7 9.2 9 10.3 5.3-1.1 9-5.5 9-10.3V6.5L13 2z"
      stroke={color}
      strokeWidth="1.5"
      fill={color}
      fillOpacity="0.18"
    />
    <path
      d="M9 13.5l2.8 2.8L17.5 10"
      stroke={color}
      strokeWidth="1.8"
      strokeLinecap="round"
      strokeLinejoin="round"
    />
  </svg>
);

const ITEMS = [
  { key: "medkit" as const, Icon: MedkitIcon, label: "Botiquín", effect: "+100 de vida", stateKey: "medkits" as const },
  { key: "ammo" as const, Icon: AmmoIcon, label: "Munición", effect: "Recarga las armas", stateKey: "ammo" as const },
  { key: "plates" as const, Icon: PlatesIcon, label: "Placas", effect: "+50 de armadura", stateKey: "plates" as const },
] as const;

export default function BackpackHUD({
  initialPayload = null,
}: {
  initialPayload?: string | null;
}) {
  const { emit, on, off, isReady } = useCef();
  const [visible, setVisible] = useState(DEV_MOCK || initialPayload != null);
  const [state, setState] = useState<BackpackState>(() => {
    if (initialPayload != null) return parsePayload(initialPayload);
    return DEV_MOCK ? { medkits: 3, ammo: 1, plates: 0 } : { medkits: 0, ammo: 0, plates: 0 };
  });
  const [selectedIdx, setSelected] = useState(0);
  const [banner, setBanner] = useState<BannerData | null>(null);
  const [cardsVisible, setCards] = useState(true);
  // The server sends backpack:focus once the player holds no game key and the
  // browser got keyboard + mouse focus. Keys are only handled after that.
  const [focused, setFocused] = useState(DEV_MOCK);
  const bannerIdRef = useRef(0);
  const bannerTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  // One close/use per opening: a second event can never reach the server.
  const sentRef = useRef(false);
  const selectedIdxRef = useRef(0);
  const stateRef = useRef(state);
  // Keys whose keydown happened while we had focus. A keyup without its
  // keydown belongs to a press that started in the game: ignore it.
  const downKeys = useRef(new Set<string>());
  // CEF only delivers keys reliably to a focused <input> (same as the login).
  const focusTrapRef = useRef<HTMLInputElement>(null);
  const focusTrap = () => focusTrapRef.current?.focus({ preventScroll: true });

  selectedIdxRef.current = selectedIdx;
  stateRef.current = state;

  const close = () => {
    if (sentRef.current) return;
    sentRef.current = true;
    emit("backpack:close");
    setVisible(false);
    setBanner(null);
  };

  const use = (idx: number) => {
    if (sentRef.current) return;
    const item = ITEMS[idx];
    if (stateRef.current[item.stateKey] <= 0) return;
    sentRef.current = true;
    // Hide the cards right away; the server answers with backpack:banner.
    setCards(false);
    emit("backpack:use", item.key);
  };

  useEffect(() => {
    const handleInit = (payload: unknown) => {
      if (bannerTimerRef.current) clearTimeout(bannerTimerRef.current);
      setState(parsePayload(String(payload ?? "")));
      setSelected(0);
      setVisible(true);
      setCards(true);
      setBanner(null);
      setFocused(false);
      sentRef.current = false;
      downKeys.current.clear();
    };

    const handleFocus = () => {
      downKeys.current.clear();
      setFocused(true);
    };

    const handleClose = () => {
      if (bannerTimerRef.current) clearTimeout(bannerTimerRef.current);
      setVisible(false);
      setBanner(null);
      setCards(true);
      setFocused(false);
    };

    const handleBanner = (payload: unknown) => {
      const [itemRaw, durRaw] = String(payload ?? "").split("|");
      const item = (itemRaw as ItemKey) || "medkit";
      const duration = parseInt(durRaw, 10) || 2000;

      if (bannerTimerRef.current) clearTimeout(bannerTimerRef.current);
      bannerIdRef.current += 1;
      setCards(false);
      setFocused(false);
      setBanner({ item, duration, id: bannerIdRef.current });
      if (item === "ammo") {
        bannerTimerRef.current = setTimeout(() => setBanner(null), duration + 150);
      }
    };

    on("backpack:init", handleInit);
    on("backpack:focus", handleFocus);
    on("backpack:close", handleClose);
    on("backpack:banner", handleBanner);
    return () => {
      off("backpack:init", handleInit);
      off("backpack:focus", handleFocus);
      off("backpack:close", handleClose);
      off("backpack:banner", handleBanner);
    };
  }, [on, off]);

  useEffect(() => {
    if (!isReady || !visible) return;
    const id = requestAnimationFrame(() => emit("backpack:ready"));
    return () => cancelAnimationFrame(id);
  }, [isReady, emit, visible]);

  useEffect(() => {
    if (!visible || !cardsVisible || !focused) return;

    const keyId = (e: KeyboardEvent) => (e.key.length === 1 ? e.key.toLowerCase() : e.key);

    const onDown = (e: KeyboardEvent) => {
      const k = keyId(e);
      downKeys.current.add(k);
      e.preventDefault();
      if (e.repeat) return;
      // Navigation is instant; it never changes focus.
      switch (k) {
        case "ArrowLeft":
        case "ArrowUp":
        case "a":
        case "w":
          setSelected(i => (i - 1 + ITEMS.length) % ITEMS.length);
          break;
        case "ArrowRight":
        case "ArrowDown":
        case "d":
        case "s":
          setSelected(i => (i + 1) % ITEMS.length);
          break;
        case "1":
        case "2":
        case "3":
          setSelected(Number(k) - 1);
          break;
      }
    };

    // Close / use act on release, so the whole key press stays in the CEF and
    // the game never ends up with a key "held" after focus goes back to it.
    const onUp = (e: KeyboardEvent) => {
      const k = keyId(e);
      if (!downKeys.current.delete(k)) return;
      e.preventDefault();
      switch (k) {
        case "Escape":
        case "y":
        case "n":
          close();
          break;
        case "Enter":
        case " ":
          use(selectedIdxRef.current);
          break;
      }
    };

    window.addEventListener("keydown", onDown, true);
    window.addEventListener("keyup", onUp, true);
    // Focus the trap now and a few times more: the browser can take a moment
    // to receive OS focus after CEF_FocusBrowser.
    focusTrap();
    const timers = [50, 150, 300, 600].map(ms => window.setTimeout(focusTrap, ms));
    const refocus = () => window.setTimeout(focusTrap, 0);
    window.addEventListener("pointerup", refocus);
    return () => {
      window.removeEventListener("keydown", onDown, true);
      window.removeEventListener("keyup", onUp, true);
      window.removeEventListener("pointerup", refocus);
      timers.forEach(t => window.clearTimeout(t));
    };
  }, [visible, cardsVisible, focused, emit]);

  if (!visible) return null;

  const selectedItem = ITEMS[selectedIdx];
  const selectedCount = selectedItem ? state[selectedItem.stateKey] : 0;
  const interactive = cardsVisible && focused;

  return (
    <div className="fixed inset-0" style={{ outline: "none", pointerEvents: interactive ? "auto" : "none" }}>
      <input
        ref={focusTrapRef}
        type="text"
        inputMode="none"
        autoComplete="off"
        spellCheck={false}
        aria-label="Backpack keyboard focus"
        value=""
        onChange={() => {}}
        className="absolute opacity-0"
        style={{ width: 1, height: 1, left: 0, top: 0, border: 0, padding: 0, margin: 0, caretColor: "transparent" }}
      />

      {banner && <UsageBanner key={banner.id} banner={banner} />}

      {!cardsVisible ? null : (
        <div className="absolute inset-0 flex items-center justify-center">
          <section
            className="select-none border border-wz-line bg-wz-ink text-wz-cream"
            style={{ width: 520, boxShadow: "0 24px 64px rgba(0,0,0,0.6)" }}
          >
            <header className="flex items-end justify-between border-b border-wz-line px-6 pb-3 pt-4">
              <h1 className="font-wz-display text-[36px] leading-none tracking-[0.03em]">Mochila</h1>
              <button
                type="button"
                tabIndex={-1}
                onClick={close}
                className="text-[13px] text-wz-text-muted underline underline-offset-4 transition-colors hover:text-wz-cream"
              >
                Cerrar
              </button>
            </header>

            <div className="grid grid-cols-3">
              {ITEMS.map((item, idx) => {
                const isSelected = idx === selectedIdx;
                const count = state[item.stateKey];
                const isEmpty = count <= 0;
                const accent = COLOR[item.key].text;
                const iconColor = isEmpty ? "#3a4033" : isSelected ? accent : "#a9a593";

                return (
                  <button
                    type="button"
                    key={item.key}
                    tabIndex={-1}
                    disabled={isEmpty}
                    onClick={() => {
                      setSelected(idx);
                      use(idx);
                    }}
                    onMouseEnter={() => setSelected(idx)}
                    className="relative flex flex-col items-start gap-3 border-r border-wz-line px-5 pb-5 pt-5 text-left last:border-r-0"
                    style={{
                      cursor: isEmpty ? "not-allowed" : "pointer",
                      background: isSelected ? "#161a13" : "transparent",
                      boxShadow: isSelected ? `inset 0 -3px 0 ${accent}` : "none",
                      opacity: isEmpty ? 0.45 : 1,
                      transition: "background 120ms ease-out, opacity 120ms ease-out",
                    }}
                  >
                    <div className="flex w-full items-center justify-between">
                      <item.Icon color={iconColor} />
                      <span className="text-[12px] tabular-nums text-wz-text-label">{idx + 1}</span>
                    </div>
                    <div
                      className="font-wz-display text-[64px] leading-[0.85] tabular-nums"
                      style={{ color: isEmpty ? "#75776a" : isSelected ? accent : "#e6dfc8" }}
                    >
                      {count}
                    </div>
                    <div>
                      <div className="text-[15px] font-semibold text-wz-cream">{item.label}</div>
                      <div className="mt-0.5 text-[13px] text-wz-text-muted">{item.effect}</div>
                    </div>
                  </button>
                );
              })}
            </div>

            <footer className="flex items-center justify-between gap-4 border-t border-wz-line px-6 py-3 text-[12px] text-wz-text-muted">
              <span>
                <b className="font-semibold text-wz-cream">A D</b> o clic para elegir ·{" "}
                <b className="font-semibold text-wz-cream">Espacio</b> usar ·{" "}
                <b className="font-semibold text-wz-cream">Y</b> cerrar
              </span>
              {selectedCount <= 0 ? <span className="text-wz-danger">Sin stock</span> : null}
            </footer>
          </section>
        </div>
      )}
    </div>
  );
}

function UsageBanner({ banner }: { banner: BannerData }) {
  const accent = COLOR[banner.item].text;
  const msg = BANNER_MSG[banner.item];
  const isFreeze = banner.item !== "ammo";

  return (
    <div className="absolute bottom-10 left-1/2" style={{ transform: "translateX(-50%)", width: 420, zIndex: 50 }}>
      <div className="wz-banner-in overflow-hidden border border-wz-line bg-wz-ink" style={{ boxShadow: "0 16px 48px rgba(0,0,0,0.6)" }}>
        <div className="flex items-center gap-4 px-5 py-3.5">
          <div className="shrink-0">
            {banner.item === "medkit" && <MedkitIcon color={accent} />}
            {banner.item === "ammo" && <AmmoIcon color={accent} />}
            {banner.item === "plates" && <PlatesIcon color={accent} />}
          </div>
          <div className="min-w-0 flex-1">
            <div className="text-[15px] font-semibold text-wz-cream">{msg.title}</div>
            <div className="text-[13px] text-wz-text-muted">{msg.sub}</div>
          </div>
          {isFreeze ? (
            <span className="shrink-0 text-[13px] tabular-nums" style={{ color: accent }}>
              {(banner.duration / 1000).toFixed(1)} s
            </span>
          ) : null}
        </div>
        {isFreeze ? (
          <div className="h-[3px] bg-wz-ink3">
            <div className="h-full" style={{ background: accent, animation: `wz-countdown ${banner.duration}ms linear forwards` }} />
          </div>
        ) : null}
      </div>
    </div>
  );
}