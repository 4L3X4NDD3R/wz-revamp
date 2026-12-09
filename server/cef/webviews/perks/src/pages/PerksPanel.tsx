import { useEffect, useMemo, useRef, useState } from "react";
import { useCef } from "@shared/CefProvider";
import PerkTree from "../components/PerkTree";
import PerkIcon from "../components/PerkIcon";
import {
  KIND_PASSIVE,
  STATE_AVAILABLE,
  STATE_LOCKED,
  STATE_OWNED,
  branchColor,
  branchLabel,
  formatMoney,
  parseMenu,
  type Perk,
  type SwapState,
} from "../types";
import "../perks.css";

const CONFIRM_MS = 3000;
const NOTICE_MS = 2600;

function swapLabel(swap: SwapState, secs: number): { text: string; color: string } {
  if (swap === "canon") return { text: "Bloqueado: evento canónico en curso", color: "#c0574a" };
  if (swap === "ok" && secs > 0) return { text: `Cambios abiertos: ${secs} s`, color: "#8fae5f" };
  return { text: "Bloqueado: reaparece para cambiar tus perks", color: "#d6a34a" };
}

function stateChip(perk: Perk): { text: string; color: string } {
  if (perk.state === STATE_OWNED) return { text: "Comprada", color: branchColor(perk.branch) };
  if (perk.state === STATE_AVAILABLE) return { text: "Disponible", color: "#e6dfc8" };
  return { text: "Bloqueada", color: "#75776a" };
}

export default function PerksPanel({ initialPayload }: { initialPayload: string | null }) {
  const { emit, on, off, isReady } = useCef();
  const [payload, setPayload] = useState(initialPayload ?? "");
  const menu = useMemo(() => parseMenu(payload), [payload]);
  const [selected, setSelected] = useState("");
  const [targetSlot, setTargetSlot] = useState(0);
  const [confirmKey, setConfirmKey] = useState("");
  const [secs, setSecs] = useState(0);
  const [notice, setNotice] = useState("");
  const [noticeVisible, setNoticeVisible] = useState(false);
  const readySent = useRef(false);
  const trapRef = useRef<HTMLInputElement>(null);

  useEffect(() => {
    setPayload(initialPayload ?? "");
  }, [initialPayload]);

  useEffect(() => {
    const onMenu = (raw: unknown) => setPayload(String(raw ?? ""));
    const onNotice = (raw: unknown) => {
      setNotice(String(raw ?? ""));
      setNoticeVisible(true);
    };
    on("perks:menu", onMenu);
    on("perks:notice", onNotice);
    return () => {
      off("perks:menu", onMenu);
      off("perks:notice", onNotice);
    };
  }, [on, off]);

  useEffect(() => {
    if (!noticeVisible) return;
    const t = window.setTimeout(() => setNoticeVisible(false), NOTICE_MS);
    return () => window.clearTimeout(t);
  }, [noticeVisible, notice]);

  useEffect(() => {
    if (!isReady || readySent.current) return;
    let cancelled = false;
    requestAnimationFrame(() => {
      requestAnimationFrame(() => {
        if (cancelled || readySent.current) return;
        readySent.current = true;
        emit("perks:ready");
      });
    });
    return () => {
      cancelled = true;
    };
  }, [isReady, emit]);

  useEffect(() => {
    if (!menu) return;
    setSecs(menu.swap === "ok" ? menu.swapSecs : 0);
    if (menu.swap !== "ok") return;
    const t = window.setInterval(() => {
      setSecs((s) => (s > 0 ? s - 1 : 0));
    }, 1000);
    return () => window.clearInterval(t);
  }, [menu]);

  useEffect(() => {
    if (!menu || selected) return;
    const first = menu.perks.find((p) => p.kind !== KIND_PASSIVE && p.state === STATE_AVAILABLE)
      || menu.perks.find((p) => p.kind !== KIND_PASSIVE);
    if (first) setSelected(first.key);
  }, [menu, selected]);

  useEffect(() => {
    if (!confirmKey) return;
    const t = window.setTimeout(() => setConfirmKey(""), CONFIRM_MS);
    return () => window.clearTimeout(t);
  }, [confirmKey]);

  const close = () => emit("perks:close");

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
        close();
      }
    };
    window.addEventListener("keydown", onKey, true);
    return () => window.removeEventListener("keydown", onKey, true);
  });

  if (!menu) {
    return (
      <div className="perks-root" style={{ alignItems: "center", justifyContent: "center" }}>
        <span style={{ fontSize: 18 }}>Cargando perks...</span>
      </div>
    );
  }

  const canSwap = menu.swap === "ok" && secs > 0;
  const status = swapLabel(menu.swap, secs);
  const actives = menu.perks.filter((p) => p.kind !== KIND_PASSIVE);
  const passives = menu.perks.filter((p) => p.kind === KIND_PASSIVE).sort((a, b) => a.order - b.order);
  const perk = actives.find((p) => p.key === selected) || null;
  const byKey = (key: string) => menu.perks.find((p) => p.key === key) || null;

  const equip = (key: string) => {
    const empty = menu.slots.findIndex((s) => !s);
    const slot = empty >= 0 ? empty : targetSlot;
    emit("perks:equip", `${slot}|${key}`);
  };

  const unequip = (slot: number) => emit("perks:unequip", String(slot));

  const buy = (p: Perk) => {
    if (confirmKey !== p.key) {
      setConfirmKey(p.key);
      return;
    }
    setConfirmKey("");
    emit("perks:buy", p.key);
  };

  const renderAction = (p: Perk) => {
    const color = branchColor(p.branch);
    if (p.state === STATE_LOCKED) {
      return (
        <button className="perks-btn is-ghost" disabled>
          Requisito pendiente
        </button>
      );
    }
    if (p.state === STATE_AVAILABLE) {
      const affordable = menu.money >= p.price;
      const confirming = confirmKey === p.key;
      return (
        <button
          className="perks-btn"
          style={{ background: confirming ? "#e6dfc8" : color }}
          disabled={!affordable}
          onClick={() => buy(p)}
        >
          {!affordable
            ? `Te faltan ${formatMoney(p.price - menu.money)}`
            : confirming
              ? `Confirmar ${formatMoney(p.price)}`
              : `Comprar por ${formatMoney(p.price)}`}
        </button>
      );
    }
    const slot = menu.slots.indexOf(p.key);
    if (slot >= 0) {
      return (
        <button className="perks-btn is-ghost" disabled={!canSwap} onClick={() => unequip(slot)}>
          Quitar del slot {slot + 1}
        </button>
      );
    }
    const full = menu.slots.every((s) => !!s);
    return (
      <button className="perks-btn" style={{ background: color }} disabled={!canSwap} onClick={() => equip(p.key)}>
        {full ? `Reemplazar slot ${targetSlot + 1}` : "Equipar"}
      </button>
    );
  };

  return (
    <div className="perks-root">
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

      <div className="perks-header">
        <div>
          <div className="perks-title">Perks</div>
          <div className="perks-subtitle">Ciclo {menu.cycle} · se reinicia con el próximo evento canónico</div>
        </div>
        <div className="perks-money">
          <div className="perks-money-label">Saldo</div>
          <div className="perks-money-value">{formatMoney(menu.money)}</div>
        </div>
      </div>

      <div className="perks-main">
        <div className="perks-tree-wrap">
          <PerkTree perks={menu.perks} slots={menu.slots} selected={selected} onSelect={setSelected} />
        </div>

        {perk ? (
          <div className="perks-detail">
            <div className="perks-detail-branch" style={{ color: branchColor(perk.branch) }}>
              {branchLabel(perk.branch)}
            </div>
            <div className="perks-detail-name">{perk.name}</div>
            <div className="perks-detail-desc">{perk.desc}</div>
            <div className="perks-chip" style={{ color: stateChip(perk).color }}>
              {stateChip(perk).text}
            </div>

            <div className="perks-req">{perk.req}</div>
            <div className="perks-bar">
              <div
                className="perks-bar-fill"
                style={{
                  background: branchColor(perk.branch),
                  transform: `scaleX(${perk.needed > 0 ? Math.min(1, perk.progress / perk.needed) : 1})`,
                }}
              />
            </div>
            <div className="perks-bar-text">
              {Math.min(perk.progress, perk.needed)}/{perk.needed}
            </div>

            {renderAction(perk)}
          </div>
        ) : null}
      </div>

      <div className="perks-bottom">
        <div>
          <div className="perks-loadout-status" style={{ color: status.color }}>
            {status.text}
          </div>
          <div className="perks-slots">
            {menu.slots.map((key, i) => {
              const p = key ? byKey(key) : null;
              const color = p ? branchColor(p.branch) : "#3a4033";
              return (
                <div
                  key={i}
                  className={`perks-slot${targetSlot === i ? " is-target" : ""}`}
                  style={p ? { borderColor: targetSlot === i ? "#e6dfc8" : color } : undefined}
                  onClick={() => {
                    setTargetSlot(i);
                    if (p) setSelected(p.key);
                  }}
                >
                  {p ? <PerkIcon perkKey={p.key} color={color} size={30} /> : null}
                  <div>
                    <div className="perks-slot-index">SLOT {i + 1}</div>
                    {p ? <div className="perks-slot-name">{p.name}</div> : <div className="perks-slot-empty">Vacío</div>}
                  </div>
                  {p && canSwap ? (
                    <span
                      className="perks-slot-remove"
                      onClick={(e) => {
                        e.stopPropagation();
                        unequip(i);
                      }}
                    >
                      Quitar
                    </span>
                  ) : null}
                </div>
              );
            })}
          </div>
          <div className="perks-hint"><b>N</b> o <b>Esc</b> para cerrar</div>
        </div>

        <div>
          <div className="perks-section-label">Pasivas</div>
          <div className="perks-passives">
            {passives.map((p) => {
              const color = branchColor(p.branch);
              return (
                <div key={p.key} className="perks-passive" style={p.active ? { borderColor: color } : undefined}>
                  <div className="perks-passive-head">
                    <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                      <PerkIcon perkKey={p.key} color={p.active ? color : "#75776a"} size={20} />
                      <span className="perks-passive-name">{p.name}</span>
                    </div>
                    <span className="perks-passive-state" style={{ color: p.active ? color : "#75776a" }}>
                      {p.active ? "ACTIVA" : "INACTIVA"}
                    </span>
                  </div>
                  <div className="perks-passive-desc">{p.desc}</div>
                </div>
              );
            })}
          </div>
        </div>
      </div>

      <div className={`perks-notice${noticeVisible ? "" : " is-hidden"}`}>{notice}</div>
    </div>
  );
}
