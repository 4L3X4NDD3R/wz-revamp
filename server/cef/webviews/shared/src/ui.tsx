// Shared building blocks for every in-game screen (except ODI, which is a diegetic terminal).
// Look: flat near-black panel, 1px olive-grey hairlines, cream text, Bebas Neue for titles
// and big numbers, Proxima for everything else. No scanlines, flicker or corner brackets.
import type { ReactNode, RefObject } from "react";

export const WZ = {
  ink: "#0f120d",
  ink2: "#161a13",
  ink3: "#1d2219",
  line: "#262c21",
  olive: "#3b4a2c",
  oliveHi: "#6f8452",
  cream: "#e6dfc8",
  creamDim: "#a9a593",
  muted: "#75776a",
  ok: "#8fae5f",
  amber: "#d6a34a",
  red: "#c0574a",
} as const;

/** Screen-wide dim layer behind a focused panel. */
export function Overlay({ children, dim = true }: { children: ReactNode; dim?: boolean }) {
  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center"
      style={{ background: dim ? "rgba(6, 8, 5, 0.72)" : "transparent" }}
    >
      {children}
    </div>
  );
}

interface PanelProps {
  title: ReactNode;
  eyebrow?: ReactNode;
  /** Right side of the header (counters, status). */
  aside?: ReactNode;
  /** Key hints shown in the footer, e.g. [["ESC", "Cerrar"]]. */
  keys?: [string, string][];
  /** Extra footer content on the right (buttons). */
  actions?: ReactNode;
  width?: number | string;
  className?: string;
  children: ReactNode;
}

export function Panel({ title, eyebrow, aside, keys, actions, width = 720, className = "", children }: PanelProps) {
  return (
    <section
      className={`wz-in relative flex max-h-[88vh] flex-col border border-wz-line bg-wz-ink text-wz-cream ${className}`}
      style={{ width: typeof width === "number" ? `min(${width}px, 94vw)` : width, boxShadow: "0 24px 64px rgba(0,0,0,0.55)" }}
    >
      <header className="flex items-end justify-between gap-6 border-b border-wz-line px-7 pb-4 pt-5">
        <div className="min-w-0">
          {eyebrow ? (
            <p className="mb-1 text-[12px] font-semibold uppercase tracking-[0.14em] text-wz-amber">{eyebrow}</p>
          ) : null}
          <h1 className="truncate font-wz-display text-[40px] leading-[0.95] tracking-[0.03em]">{title}</h1>
        </div>
        {aside ? <div className="shrink-0 text-right text-[13px] text-wz-text-muted">{aside}</div> : null}
      </header>
      <div className="min-h-0 flex-1">{children}</div>
      {keys?.length || actions ? (
        <footer className="flex items-center justify-between gap-4 border-t border-wz-line px-7 py-3">
          <KeyHints keys={keys ?? []} />
          {actions ? <div className="flex shrink-0 gap-2">{actions}</div> : null}
        </footer>
      ) : null}
    </section>
  );
}

export function Kbd({ children }: { children: ReactNode }) {
  return (
    <kbd className="inline-flex min-w-[22px] items-center justify-center border border-wz-line bg-wz-ink2 px-1.5 py-[1px] font-wz text-[11px] font-semibold text-wz-cream">
      {children}
    </kbd>
  );
}

export function KeyHints({ keys }: { keys: [string, string][] }) {
  return (
    <div className="flex flex-wrap items-center gap-x-4 gap-y-1 text-[12px] text-wz-text-muted">
      {keys.map(([k, label]) => (
        <span key={k + label} className="inline-flex items-center gap-1.5">
          <Kbd>{k}</Kbd>
          {label}
        </span>
      ))}
    </div>
  );
}

interface TabsProps<T extends string> {
  tabs: { id: T; label: string; count?: number }[];
  active: T;
  onSelect: (id: T) => void;
  className?: string;
}

export function Tabs<T extends string>({ tabs, active, onSelect, className = "" }: TabsProps<T>) {
  return (
    <nav className={`flex flex-wrap gap-6 border-b border-wz-line px-7 ${className}`} role="tablist">
      {tabs.map((t) => {
        const on = t.id === active;
        return (
          <button
            key={t.id}
            type="button"
            role="tab"
            aria-selected={on}
            onClick={() => onSelect(t.id)}
            className={`-mb-px border-b-2 pb-2.5 pt-3 text-[14px] font-semibold transition-colors ${
              on ? "border-wz-cream text-wz-cream" : "border-transparent text-wz-text-label hover:text-wz-cream"
            }`}
          >
            {t.label}
            {t.count !== undefined ? <span className="ml-1.5 font-normal text-wz-text-label">{t.count}</span> : null}
          </button>
        );
      })}
    </nav>
  );
}

type ButtonTone = "primary" | "secondary" | "danger";

export function Button({
  tone = "secondary",
  disabled,
  onClick,
  children,
  className = "",
  type = "button",
}: {
  tone?: ButtonTone;
  disabled?: boolean;
  onClick?: () => void;
  children: ReactNode;
  className?: string;
  type?: "button" | "submit";
}) {
  const tones: Record<ButtonTone, string> = {
    primary: "bg-wz-cream text-wz-ink hover:bg-[#f1ebd6] disabled:bg-[#8e8a79]",
    secondary: "border border-wz-line bg-transparent text-wz-cream hover:border-wz-accent-light disabled:text-wz-text-label",
    danger: "bg-wz-danger text-white hover:brightness-110",
  };
  return (
    <button
      type={type}
      disabled={disabled}
      onClick={onClick}
      className={`px-5 py-2 font-wz-display text-[20px] leading-none tracking-[0.06em] transition-colors disabled:cursor-not-allowed ${tones[tone]} ${className}`}
    >
      {children}
    </button>
  );
}

/** Small square status marker + label (no pulsing dots). */
export function State({ tone, children }: { tone: "ok" | "warn" | "bad" | "muted"; children: ReactNode }) {
  const color = { ok: WZ.ok, warn: WZ.amber, bad: WZ.red, muted: WZ.muted }[tone];
  return (
    <span className="inline-flex items-center gap-2 text-[13px] font-semibold" style={{ color }}>
      <span aria-hidden className="inline-block h-[7px] w-[7px]" style={{ background: color }} />
      {children}
    </span>
  );
}

/** Big number with a small label under it. */
export function Figure({ label, value, tone }: { label: string; value: ReactNode; tone?: "amber" | "ok" | "bad" }) {
  const color = tone === "amber" ? WZ.amber : tone === "ok" ? WZ.ok : tone === "bad" ? WZ.red : WZ.cream;
  return (
    <div>
      <div className="font-wz-display text-[44px] leading-none tabular-nums" style={{ color }}>
        {value}
      </div>
      <div className="mt-1 text-[12px] text-wz-text-muted">{label}</div>
    </div>
  );
}

/** Invisible input that keeps keyboard focus inside CEF so key handlers fire. */
export function FocusTrap({ inputRef }: { inputRef: RefObject<HTMLInputElement> }) {
  return (
    <input
      ref={inputRef}
      aria-hidden
      tabIndex={0}
      className="pointer-events-none absolute h-px w-px opacity-0"
      style={{ left: 0, top: 0 }}
      autoFocus
    />
  );
}
