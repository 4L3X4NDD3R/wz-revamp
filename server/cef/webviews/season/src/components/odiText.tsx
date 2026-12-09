import { useEffect, useRef, useState, type ReactNode } from "react";

type Token = { text: string; redacted: boolean };

const REDACT_RE = /\[\[(.+?)\]\]/g;

/** Splits `[[secret]]` markers into redacted tokens. */
export function tokenize(text: string): Token[] {
  const out: Token[] = [];
  let last = 0;
  for (const m of text.matchAll(REDACT_RE)) {
    const start = m.index ?? 0;
    if (start > last) out.push({ text: text.slice(last, start), redacted: false });
    out.push({ text: m[1], redacted: true });
    last = start + m[0].length;
  }
  if (last < text.length) out.push({ text: text.slice(last), redacted: false });
  return out;
}

export function tokensLength(tokens: Token[]): number {
  return tokens.reduce((n, t) => n + t.text.length, 0);
}

/** Renders tokens up to `limit` visible characters. */
export function RedactedText({ tokens, limit }: { tokens: Token[]; limit: number }) {
  const nodes: ReactNode[] = [];
  let left = limit;
  for (let i = 0; i < tokens.length && left > 0; i++) {
    const t = tokens[i];
    const slice = t.text.slice(0, left);
    left -= slice.length;
    nodes.push(
      t.redacted ? (
        <span key={i} className="odi-redact" title="redactado">
          {slice}
        </span>
      ) : (
        <span key={i}>{slice}</span>
      )
    );
  }
  return <>{nodes}</>;
}

/** Reveals `total` characters over time; `skip()` shows everything. */
export function useTypewriter(total: number, active: boolean, charsPerSecond = 1400) {
  const [shown, setShown] = useState(0);
  const shownRef = useRef(0);
  const skipped = useRef(false);

  useEffect(() => {
    if (!active) return;
    if (skipped.current || shownRef.current >= total) {
      shownRef.current = total;
      setShown(total);
      return;
    }
    let raf = 0;
    let prev = performance.now();
    const tick = (now: number) => {
      const step = Math.max(1, Math.round(((now - prev) / 1000) * charsPerSecond));
      prev = now;
      shownRef.current = Math.min(total, shownRef.current + step);
      setShown(shownRef.current);
      if (shownRef.current < total) raf = requestAnimationFrame(tick);
    };
    raf = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(raf);
  }, [active, total, charsPerSecond]);

  const skip = () => {
    skipped.current = true;
    shownRef.current = total;
    setShown(total);
  };

  return { shown: Math.min(shown, total), done: !active || shown >= total, skip };
}

/** ASCII reliability bar: [#######---] 70% */
export function ReliabilityBar({ value }: { value: number }) {
  const filled = Math.round(value / 10);
  return (
    <span className="whitespace-pre">
      [<span className="odi-accent">{"#".repeat(filled)}</span>
      <span style={{ color: "var(--odi-dim)" }}>{"-".repeat(10 - filled)}</span>] {String(value).padStart(3, " ")}%
    </span>
  );
}

/** Deterministic hex noise for sealed fragments. */
export function sealedNoise(seed: number, lines = 4): string[] {
  let x = (seed * 2654435761) >>> 0 || 1;
  const next = () => {
    x ^= x << 13;
    x >>>= 0;
    x ^= x >>> 17;
    x ^= x << 5;
    x >>>= 0;
    return x;
  };
  const out: string[] = [];
  for (let l = 0; l < lines; l++) {
    const groups: string[] = [];
    for (let g = 0; g < 8; g++) groups.push((next() & 0xffff).toString(16).toUpperCase().padStart(4, "0"));
    out.push(groups.join(" "));
  }
  return out;
}
