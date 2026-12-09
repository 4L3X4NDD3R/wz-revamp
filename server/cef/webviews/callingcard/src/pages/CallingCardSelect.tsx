import { useEffect, useMemo, useRef, useState } from "react";
import { useCef } from "@shared/CefProvider";
import { Button, KeyHints } from "@shared/ui";
import { BannerImage, ClanBadge } from "./CallingCardToast";

type CardDef = {
  key: string;
  name: string;
  rarity: number;
  unlocked: boolean;
  progress: number;
  needed: number;
  req: string;
};

type MenuState = {
  equipped: string;
  equippedName?: string;
  collected: [number, number];
  page: number;
  pageSize: number;
  total: number;
  clanTag: string;
  clanSlug: string;
  clanColor: string;
  score: number;
  cards: CardDef[];
};

// Muted rarity tiers that sit on the olive palette.
const RARITY_COLOR = ["#a9a593", "#7fa3c4", "#a98bc9", "#d6a34a"];
const RARITY_LABEL = ["Común", "Rara", "Épica", "Legendaria"];

function parseMenu(raw: string): MenuState | null {
  try {
    const data = JSON.parse(raw) as MenuState;
    if (!data || !Array.isArray(data.cards)) return null;
    return data;
  } catch {
    return null;
  }
}

function LockIcon({ size = 16 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden>
      <path
        d="M7 11V8a5 5 0 0 1 10 0v3"
        stroke="#fff"
        strokeWidth="2"
        strokeLinecap="round"
      />
      <rect x="5" y="11" width="14" height="10" rx="2" fill="#fff" />
    </svg>
  );
}

export default function CallingCardSelect({ initialPayload }: { initialPayload: string | null }) {
  const { emit, on, off, isReady } = useCef();
  const [payload, setPayload] = useState(initialPayload ?? "");
  const menu = useMemo(() => parseMenu(payload), [payload]);
  const [selected, setSelected] = useState(0);
  const readySent = useRef(false);
  const trapRef = useRef<HTMLInputElement>(null);

  const closeMenu = () => {
    emit("callingcard:close");
  };

  useEffect(() => {
    setPayload(initialPayload ?? "");
  }, [initialPayload]);

  useEffect(() => {
    const onMenu = (raw: unknown) => setPayload(String(raw ?? ""));
    on("callingcard:menu", onMenu);
    return () => off("callingcard:menu", onMenu);
  }, [on, off]);

  useEffect(() => {
    if (!isReady || readySent.current) return;
    let cancelled = false;
    requestAnimationFrame(() => {
      requestAnimationFrame(() => {
        if (cancelled || readySent.current) return;
        readySent.current = true;
        emit("callingcard:ready");
      });
    });
    return () => {
      cancelled = true;
    };
  }, [isReady, emit]);

  useEffect(() => {
    setSelected(0);
  }, [menu?.page, menu?.cards.length]);

  const focusTrap = () => {
    trapRef.current?.focus({ preventScroll: true });
  };

  useEffect(() => {
    focusTrap();
    const onPointerUp = () => window.setTimeout(focusTrap, 0);
    window.addEventListener("pointerup", onPointerUp);
    return () => window.removeEventListener("pointerup", onPointerUp);
  }, [payload]);

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape" || e.key === "n" || e.key === "N") {
        e.preventDefault();
        e.stopPropagation();
        closeMenu();
        return;
      }

      const cards = menu?.cards ?? [];
      if (!menu || cards.length === 0) return;

      const cols = 3;
      const maxPage =
        menu.pageSize > 0 ? Math.max(0, Math.ceil(menu.total / menu.pageSize) - 1) : 0;

      if (e.key === "ArrowRight" || e.key === "d" || e.key === "D") {
        setSelected((s) => Math.min(cards.length - 1, s + 1));
        e.preventDefault();
      } else if (e.key === "ArrowLeft" || e.key === "a" || e.key === "A") {
        setSelected((s) => Math.max(0, s - 1));
        e.preventDefault();
      } else if (e.key === "ArrowDown" || e.key === "s" || e.key === "S") {
        setSelected((s) => Math.min(cards.length - 1, s + cols));
        e.preventDefault();
      } else if (e.key === "ArrowUp" || e.key === "w" || e.key === "W") {
        setSelected((s) => Math.max(0, s - cols));
        e.preventDefault();
      } else if (e.key === "Enter" || e.key === " ") {
        const card = cards[selected];
        if (card?.unlocked) emit("callingcard:equip", card.key);
        e.preventDefault();
      } else if (e.key === "PageDown" || e.key === "e" || e.key === "E") {
        if (menu.page < maxPage) emit("callingcard:page", String(menu.page + 1));
        e.preventDefault();
      } else if (e.key === "PageUp" || e.key === "q" || e.key === "Q") {
        if (menu.page > 0) emit("callingcard:page", String(menu.page - 1));
        e.preventDefault();
      }
    };

    window.addEventListener("keydown", onKey, true);
    const trap = trapRef.current;
    trap?.addEventListener("keydown", onKey);
    return () => {
      window.removeEventListener("keydown", onKey, true);
      trap?.removeEventListener("keydown", onKey);
    };
  }, [menu, selected, emit]);

  const cards = menu?.cards ?? [];
  const active = cards[selected] ?? null;
  const maxPage =
    menu && menu.pageSize > 0 ? Math.max(0, Math.ceil(menu.total / menu.pageSize) - 1) : 0;

  const equip = (key: string, unlocked: boolean) => {
    if (!unlocked) return;
    emit("callingcard:equip", key);
  };

  if (!menu) {
    return (
      <div className="fixed inset-0 flex items-center justify-center" style={{ background: "rgba(6,8,5,0.72)" }}>
        <span className="text-[16px] text-wz-text-muted">Cargando calling cards…</span>
      </div>
    );
  }

  const rarity = Math.min(3, Math.max(0, active?.rarity ?? 0));
  const keys: [string, string][] = [["WASD", "Elegir"], ["Enter", "Equipar"], ["Esc", "Cerrar"]];
  if (maxPage > 0) keys.splice(2, 0, ["Q/E", "Página"]);

  return (
    <div className="fixed inset-0 z-[70] flex items-center justify-center" style={{ background: "rgba(6,8,5,0.72)" }}>
      <input
        ref={trapRef}
        type="text"
        inputMode="none"
        autoComplete="off"
        value=""
        onChange={() => {}}
        autoFocus
        aria-hidden
        tabIndex={0}
        className="pointer-events-none absolute h-px w-px opacity-0"
        style={{ left: 0, top: 0 }}
      />

      <section
        className="wz-in flex flex-col border border-wz-line bg-wz-ink text-wz-cream"
        style={{ width: "min(1120px, 96vw)", maxHeight: "90vh", boxShadow: "0 28px 80px rgba(0,0,0,0.6)" }}
      >
        <header className="flex items-end justify-between border-b border-wz-line px-7 pb-4 pt-5">
          <div>
            <p className="mb-1 text-[12px] font-semibold uppercase tracking-[0.14em] text-wz-amber">Colección</p>
            <h1 className="font-wz-display text-[40px] leading-[0.95] tracking-[0.03em]">Calling cards</h1>
          </div>
          <div className="text-right text-[13px] text-wz-text-muted">
            <span className="font-wz-display text-[28px] leading-none text-wz-cream tabular-nums">
              {menu.collected?.[0] ?? 0}
            </span>{" "}
            de {menu.collected?.[1] ?? menu.total} desbloqueadas
          </div>
        </header>

        <div className="flex min-h-0 flex-1">
          <div className="flex w-[62%] flex-col border-r border-wz-line">
            <div className="wz-scroll grid flex-1 content-start gap-3 p-5" style={{ gridTemplateColumns: "repeat(3, minmax(0, 1fr))", maxHeight: 500 }}>
              {cards.map((card, i) => {
                const isSel = i === selected;
                const tier = RARITY_COLOR[Math.min(3, Math.max(0, card.rarity))];
                const isEquipped = menu.equipped === card.key && card.unlocked;
                return (
                  <button
                    key={card.key}
                    type="button"
                    onMouseEnter={() => setSelected(i)}
                    onClick={() => {
                      setSelected(i);
                      equip(card.key, card.unlocked);
                    }}
                    className="relative border bg-wz-ink2 p-2 text-left outline-none transition-colors"
                    style={{ borderColor: isSel ? "#e6dfc8" : "#262c21" }}
                  >
                    <div className="relative overflow-hidden" style={{ aspectRatio: "4 / 1" }}>
                      <BannerImage bannerKey={card.key} width={200} />
                      {!card.unlocked ? (
                        <div className="absolute inset-0 flex items-end justify-end bg-black/55 p-1.5">
                          <LockIcon size={14} />
                        </div>
                      ) : null}
                    </div>
                    <div className="mt-2 flex items-center gap-2 px-0.5">
                      <span aria-hidden className="inline-block h-[7px] w-[7px] shrink-0" style={{ background: tier }} />
                      <span className={`truncate text-[13px] ${card.unlocked ? "text-wz-cream" : "text-wz-text-label"}`}>
                        {card.name}
                      </span>
                      {isEquipped ? <span className="ml-auto shrink-0 text-[11px] font-semibold text-wz-amber">En uso</span> : null}
                    </div>
                  </button>
                );
              })}
            </div>

            {maxPage > 0 ? (
              <div className="flex items-center justify-center gap-4 border-t border-wz-line py-3">
                <Button
                  disabled={menu.page <= 0}
                  onClick={() => {
                    if (menu.page > 0) emit("callingcard:page", String(menu.page - 1));
                  }}
                >
                  Anterior
                </Button>
                <span className="min-w-[80px] text-center text-[14px] tabular-nums text-wz-text-muted">
                  {menu.page + 1} de {maxPage + 1}
                </span>
                <Button
                  disabled={menu.page >= maxPage}
                  onClick={() => {
                    if (menu.page < maxPage) emit("callingcard:page", String(menu.page + 1));
                  }}
                >
                  Siguiente
                </Button>
              </div>
            ) : null}
          </div>

          <aside className="flex flex-1 flex-col p-6">
            {active ? (
              <>
                <div className="relative w-full overflow-hidden border border-wz-line" style={{ aspectRatio: "4 / 1" }}>
                  <BannerImage bannerKey={active.key} width={440} />
                  {!active.unlocked ? (
                    <div className="absolute inset-0 flex items-center justify-center bg-black/55">
                      <LockIcon size={28} />
                    </div>
                  ) : null}
                </div>

                <h2 className="mt-5 font-wz-display text-[36px] leading-none tracking-[0.02em]">{active.name}</h2>
                <div className="mt-2 inline-flex items-center gap-2 text-[14px] font-semibold" style={{ color: RARITY_COLOR[rarity] }}>
                  <span aria-hidden className="inline-block h-[7px] w-[7px]" style={{ background: RARITY_COLOR[rarity] }} />
                  {RARITY_LABEL[rarity]}
                </div>

                <p className="mt-4 text-[15px] leading-relaxed text-wz-text-muted">{active.req}</p>
                {active.needed > 0 ? (
                  <div className="mt-3">
                    <div className="mb-1 flex justify-between text-[12px] text-wz-text-label">
                      <span>Progreso</span>
                      <span className="tabular-nums">
                        {Math.min(active.progress, active.needed)} / {active.needed}
                        {/horas/i.test(active.req) ? " h" : ""}
                      </span>
                    </div>
                    <div className="h-[6px] bg-wz-ink3">
                      <div
                        className="h-full"
                        style={{
                          width: `${Math.min(100, (active.progress / Math.max(1, active.needed)) * 100)}%`,
                          background: active.unlocked ? "#8fae5f" : "#6f8452",
                        }}
                      />
                    </div>
                  </div>
                ) : null}

                <div className="mt-auto pt-6">
                  <div className="mb-2 text-[12px] font-semibold text-wz-text-label">
                    Así te ven al eliminarte · {menu.equippedName || menu.equipped || "Warzone"}
                  </div>
                  {/* Toast-like preview: badge | banner | score */}
                  <div className="grid items-center gap-3 border border-wz-line bg-wz-ink2 px-3 py-2.5" style={{ gridTemplateColumns: "auto 1fr auto" }}>
                    <ClanBadge tag={menu.clanTag} slug={menu.clanSlug} color={menu.clanColor} size={44} />
                    <BannerImage bannerKey={menu.equipped || "warzone"} />
                    <div className="min-w-[48px] text-center font-wz-display text-[30px] leading-none tabular-nums">{menu.score}</div>
                  </div>
                </div>
              </>
            ) : (
              <p className="text-[15px] text-wz-text-muted">No hay cards en esta página.</p>
            )}
          </aside>
        </div>

        <footer className="flex items-center justify-between gap-4 border-t border-wz-line px-7 py-3">
          <KeyHints keys={keys} />
          <Button onClick={closeMenu}>Cerrar</Button>
        </footer>
      </section>
    </div>
  );
}