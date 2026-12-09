import { useCallback, useEffect, useMemo, useRef, useState, type CSSProperties, type FormEvent, type KeyboardEvent as ReactKeyboardEvent } from "react";
import { useCef } from "@shared/CefProvider";
import { odiSound, unlockOdiAudio } from "@season/odiSound";

// Login / register as an ODI terminal: a short connection sequence with real
// server data, then the password prompt. Same CEF events as the old
// PasswordGate (auth:init / auth:error / auth:close in, auth:ready /
// auth:submit / auth:cancel out). warzone.asi hides SA-MP's chat meanwhile.

type AuthMode = "login" | "register";
type Tone = "fg" | "dim" | "accent" | "danger";
type Phase = "boot" | "prompt" | "confirm" | "verifying" | "exit" | "granted" | "blocked" | "waiting";
/** Launcher handshake as the server sees it (older servers send nothing: "ok"). */
type ClientState = "ok" | "pending" | "blocked";

interface AuthInfo {
  mode: AuthMode;
  name: string;
  online: number | null;
  max: number | null;
  season: string;
  client: ClientState;
}

interface Entry {
  text: string;
  result?: string;
  tone?: Tone;
  resultTone?: Tone;
}

interface Line extends Entry {
  key: number;
}

const DOT_COLUMN = 44;
const MIN_LEN = 6;
const MAX_LEN = 32;
const BOOT_COUNT_KEY = "wz:login-boots";

function parseInit(raw: string): AuthInfo {
  const [mode = "login", name = "", online = "", max = "", season = "", verified = ""] = raw.split("|");
  const num = (v: string) => (v === "" || Number.isNaN(Number(v)) ? null : Number(v));
  return {
    mode: mode === "register" ? "register" : "login",
    name,
    online: num(online),
    max: num(max),
    season,
    client: verified === "0" ? "blocked" : verified === "2" ? "pending" : "ok",
  };
}

function parseError(raw: string): { message: string; attemptsLeft?: number } {
  const parts = raw.split("|");
  if (parts.length >= 2 && !Number.isNaN(Number(parts[parts.length - 1]))) {
    const attemptsLeft = Number(parts.pop());
    return { message: parts.join("|"), attemptsLeft };
  }
  return { message: raw };
}

/** Terminal text has no accents (same as the rest of the ODI). */
function term(text: string): string {
  return text
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .toUpperCase()
    .replace(/\.+$/, "");
}

/** Client without the launcher handshake: the server kicks it a few seconds later. */
function isBlocked(info: AuthInfo | null): boolean {
  return info?.client === "blocked";
}

function isPending(info: AuthInfo | null): boolean {
  return info?.client === "pending";
}

function bootScript(info: AuthInfo): Entry[] {
  if (isBlocked(info)) {
    return [
      { text: "O.D.I. TERMINAL DE ACCESO 2.71", tone: "dim" },
      { text: "" },
      { text: "ESTABLECIENDO ENLACE CON EL SERVIDOR", result: "OK", resultTone: "accent" },
      { text: "VERIFICANDO CLIENTE WARZONE", result: "FALLO", resultTone: "danger" },
      { text: "" },
      { text: "ACCESO BLOQUEADO: CLIENTE NO VERIFICADO.", tone: "danger" },
      { text: "CIERRE EL JUEGO (/q) E INGRESE CON EL WARZONE LAUNCHER." },
      { text: "" },
      { text: "DESCONECTANDO...", tone: "dim" },
    ];
  }
  if (isPending(info)) {
    // Server re-sends init once the handshake lands (or times out).
    return [
      { text: "O.D.I. TERMINAL DE ACCESO 2.71", tone: "dim" },
      { text: "" },
      { text: "ESTABLECIENDO ENLACE CON EL SERVIDOR", result: "OK", resultTone: "accent" },
      { text: "VERIFICANDO CLIENTE WARZONE", result: "ESPERANDO", resultTone: "dim" },
    ];
  }
  const register = info.mode === "register";
  const network =
    info.online !== null && info.max !== null ? `${info.online}/${info.max}` : "SIN DATOS";
  return [
    { text: "O.D.I. TERMINAL DE ACCESO 2.71", tone: "dim" },
    { text: "" },
    { text: "ESTABLECIENDO ENLACE CON EL SERVIDOR", result: "OK", resultTone: "accent" },
    { text: "VERIFICANDO CLIENTE WARZONE", result: "OK", resultTone: "accent" },
    { text: "OPERADORES EN LINEA", result: network },
    {
      text: "ESTADO DE LA RED",
      result: info.season ? `TEMPORADA "${term(info.season)}"` : "PRETEMPORADA",
    },
    { text: "IDENTIFICANDO OPERADOR", result: info.name || "DESCONOCIDO", resultTone: "accent" },
    {
      text: "CONSULTANDO REGISTRO",
      result: register ? "SIN ANTECEDENTES" : "ENCONTRADO",
    },
    { text: "" },
    register
      ? { text: `OPERADOR NUEVO. DEFINA UNA CLAVE DE ACCESO (${MIN_LEN} A ${MAX_LEN} CARACTERES).` }
      : { text: "CREDENCIAL REQUERIDA." },
  ];
}

/** Each check line takes two steps (label with dots, then result). */
function bootTimeline(script: Entry[]): Array<{ index: number; withResult: boolean }> {
  const steps: Array<{ index: number; withResult: boolean }> = [];
  script.forEach((entry, index) => {
    if (entry.result) steps.push({ index, withResult: false });
    steps.push({ index, withResult: true });
  });
  return steps;
}

function readBoots(): number {
  try {
    return Number(window.localStorage.getItem(BOOT_COUNT_KEY) ?? "0") || 0;
  } catch {
    return 0;
  }
}

function countBoot() {
  try {
    window.localStorage.setItem(BOOT_COUNT_KEY, String(readBoots() + 1));
  } catch {
    // storage unavailable: every boot runs at full length
  }
}

function toneStyle(tone: Tone | undefined): CSSProperties | undefined {
  switch (tone) {
    case "dim":
      return { color: "var(--odi-dim)" };
    case "accent":
      return { color: "var(--odi-accent)", textShadow: "0 0 8px var(--odi-accent-dim)" };
    case "danger":
      return { color: "#ff5a4d", textShadow: "0 0 8px rgba(255, 90, 77, 0.45)" };
    default:
      return undefined;
  }
}

function TermLine({ entry, showResult = true }: { entry: Entry; showResult?: boolean }) {
  if (!entry.result) {
    return <p style={toneStyle(entry.tone)}>{entry.text || " "}</p>;
  }
  const dots = ".".repeat(Math.max(3, DOT_COLUMN - entry.text.length));
  return (
    <p style={toneStyle(entry.tone)}>
      {entry.text} <span style={{ color: "var(--odi-dim)" }}>{dots}</span>{" "}
      {showResult ? <span style={toneStyle(entry.resultTone)}>{entry.result}</span> : null}
    </p>
  );
}

function useClock() {
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const t = window.setInterval(() => setNow(new Date()), 1000);
    return () => window.clearInterval(t);
  }, []);
  return now.toLocaleTimeString("es-AR", { hour12: false });
}

export default function LoginTerminal() {
  const { emit, on, off, isReady } = useCef();
  const clock = useClock();

  const [info, setInfo] = useState<AuthInfo | null>(null);
  const [phase, setPhase] = useState<Phase>("boot");
  const [bootStep, setBootStep] = useState(0);
  const [lines, setLines] = useState<Line[]>([]);
  const [password, setPassword] = useState("");
  const [closing, setClosing] = useState(false);

  const firstPassword = useRef("");
  const lineKey = useRef(0);
  const inputRef = useRef<HTMLInputElement>(null);
  const endRef = useRef<HTMLDivElement>(null);
  const infoRef = useRef<AuthInfo | null>(null);
  const stepMs = useRef(150);

  const script = useMemo(() => (info ? bootScript(info) : []), [info]);
  const timeline = useMemo(() => bootTimeline(script), [script]);
  const register = info?.mode === "register";

  const push = useCallback((...entries: Entry[]) => {
    setLines((prev) => [...prev, ...entries.map((e) => ({ ...e, key: ++lineKey.current }))].slice(-40));
  }, []);

  // ------------------------------------------------------------ CEF events
  useEffect(() => {
    const handleInit = (payload: unknown) => {
      const next = parseInit(String(payload ?? ""));
      const prev = infoRef.current;
      // The server re-sends init when the browser reports ready; do not restart
      // the sequence for the same player and mode.
      // A change in the handshake state (verifying -> ok/blocked, late
      // handshake after blocked) restarts the sequence with the new data.
      const changed = prev?.client !== next.client;
      if (prev && prev.name === next.name && prev.mode === next.mode && !changed) {
        infoRef.current = next;
        return;
      }
      infoRef.current = next;
      // Coming from "verifying" the first lines are already on screen: go fast.
      stepMs.current = prev || readBoots() > 0 ? 70 : 150;
      if (!prev) countBoot();
      firstPassword.current = "";
      setInfo(next);
      setLines([]);
      setPassword("");
      setClosing(false);
      setBootStep(0);
      setPhase("boot");
    };

    const handleError = (payload: unknown) => {
      const parsed = parseError(String(payload ?? ""));
      const entries: Entry[] = [{ text: `ACCESO DENEGADO: ${term(parsed.message)}.`, tone: "danger" }];
      if (parsed.attemptsLeft !== undefined) {
        entries.push({
          text: `${parsed.attemptsLeft} ${parsed.attemptsLeft === 1 ? "INTENTO RESTANTE" : "INTENTOS RESTANTES"}.`,
          tone: "dim",
        });
      }
      push(...entries);
      odiSound.denied();
      firstPassword.current = "";
      setPassword("");
      setPhase("prompt");
    };

    const handleClose = () => {
      const current = infoRef.current;
      if (isBlocked(current)) {
        // Kicked for not using the launcher: just switch the tube off.
        setClosing(true);
        infoRef.current = null;
        return;
      }
      const name = current?.name ?? "";
      push({ text: "" }, { text: `ACCESO CONCEDIDO. BIENVENIDO, ${name}.`, tone: "accent" });
      odiSound.granted();
      setPhase("granted");
      // App swaps to a blank frame ~700ms after auth:close; switch the tube off first.
      window.setTimeout(() => setClosing(true), 380);
      infoRef.current = null;
    };

    on("auth:init", handleInit);
    on("auth:error", handleError);
    on("auth:close", handleClose);
    return () => {
      off("auth:init", handleInit);
      off("auth:error", handleError);
      off("auth:close", handleClose);
    };
  }, [on, off, push]);

  // Server keeps the browser hidden until this fires, then shows + re-sends init.
  useEffect(() => {
    if (isReady) emit("auth:ready");
  }, [isReady, emit]);

  // ------------------------------------------------------------ boot sequence
  const blocked = isBlocked(info);
  const pending = isPending(info);

  const finishBoot = useCallback(() => {
    setBootStep(timeline.length);
    setPhase((p) => (p === "boot" ? (blocked ? "blocked" : pending ? "waiting" : "prompt") : p));
    if (blocked) odiSound.denied();
  }, [timeline.length, blocked, pending]);

  useEffect(() => {
    if (!info || phase !== "boot") return;
    if (bootStep >= timeline.length) {
      finishBoot();
      return;
    }
    const step = timeline[bootStep];
    const t = window.setTimeout(() => {
      if (bootStep === 0) odiSound.post();
      else if (step.withResult && script[step.index].result) odiSound.select();
      else if (script[step.index].text) odiSound.bootLine();
      setBootStep((s) => s + 1);
    }, bootStep === 0 ? 260 : stepMs.current);
    return () => window.clearTimeout(t);
  }, [info, phase, bootStep, timeline, script, finishBoot]);

  const inputActive = phase === "prompt" || phase === "confirm" || phase === "exit";
  // The hidden input is focused from the start so typing during the boot
  // sequence lands in the password and skips the rest of the animation.
  const inputFocusable = inputActive || (phase === "boot" && !blocked && !pending);

  useEffect(() => {
    if (inputFocusable) inputRef.current?.focus();
  }, [inputFocusable, info]);

  useEffect(() => {
    endRef.current?.scrollIntoView({ block: "end" });
  }, [lines, bootStep, phase]);

  // ------------------------------------------------------------ actions
  const promptLabel =
    phase === "confirm" ? "CONFIRME LA CLAVE" : register ? "DEFINA LA CLAVE" : "CLAVE DE ACCESO";
  const masked = (value: string) => "*".repeat(value.length);

  const submit = () => {
    const value = password;
    if (phase === "prompt" && value.length < MIN_LEN) {
      push(
        { text: `${promptLabel}: ${masked(value)}` },
        { text: `CLAVE DEMASIADO CORTA (MINIMO ${MIN_LEN} CARACTERES).`, tone: "danger" }
      );
      odiSound.denied();
      setPassword("");
      return;
    }

    if (register && phase === "prompt") {
      firstPassword.current = value;
      push({ text: `${promptLabel}: ${masked(value)}` });
      setPassword("");
      setPhase("confirm");
      return;
    }

    if (register && phase === "confirm" && value !== firstPassword.current) {
      push(
        { text: `${promptLabel}: ${masked(value)}` },
        { text: "LAS CLAVES NO COINCIDEN. INTENTE DE NUEVO.", tone: "danger" }
      );
      odiSound.denied();
      firstPassword.current = "";
      setPassword("");
      setPhase("prompt");
      return;
    }

    push({ text: `${promptLabel}: ${masked(value)}` }, { text: "VERIFICANDO CREDENCIAL...", tone: "dim" });
    odiSound.seek();
    setPassword("");
    setPhase("verifying");
    emit("auth:submit", value);
  };

  // omp-cef delivers typed letters as character events; keydown is not reliable
  // for them in game (it is for Escape), so typing sounds and the S/N answer are
  // driven by the text change and Enter by the form submit.
  const answerExit = (yes: boolean) => {
    odiSound.enter();
    if (yes) {
      push({ text: "SALIR DEL SERVIDOR? [S/N] S" }, { text: "DESCONECTANDO...", tone: "dim" });
      setPhase("verifying");
      emit("auth:cancel");
    } else {
      push({ text: "SALIR DEL SERVIDOR? [S/N] N" });
      setPhase(firstPassword.current ? "confirm" : "prompt");
    }
  };

  const onChange = (value: string) => {
    unlockOdiAudio();
    if (phase === "boot") finishBoot();
    if (phase === "exit") {
      const c = value.slice(-1).toLowerCase();
      if (c === "s" || c === "y") answerExit(true);
      else if (c === "n") answerExit(false);
      return;
    }
    const next = value.slice(0, MAX_LEN);
    if (next.length !== password.length) odiSound.key();
    setPassword(next);
  };

  const onSubmitForm = (e: FormEvent) => {
    e.preventDefault();
    unlockOdiAudio();
    if (phase === "boot") {
      finishBoot();
      return;
    }
    if (phase === "exit") {
      answerExit(false);
      return;
    }
    odiSound.enter();
    submit();
  };

  const onKeyDown = (e: ReactKeyboardEvent<HTMLInputElement>) => {
    unlockOdiAudio();
    if (phase === "boot" && e.key.length !== 1) {
      e.preventDefault();
      finishBoot();
      return;
    }
    if (e.key !== "Escape") return;
    e.preventDefault();
    if (phase === "exit") {
      answerExit(false);
      return;
    }
    setPassword("");
    setPhase("exit");
  };

  if (!info) return null;

  const current = phase === "boot" ? timeline[Math.min(bootStep, timeline.length - 1)] : null;
  const visible = phase === "boot" ? (current ? current.index + 1 : 0) : script.length;

  return (
    <div className="odi-root fixed inset-0 z-10 bg-black" onPointerDownCapture={unlockOdiAudio}>
      <div
        className={`odi-screen absolute inset-0 ${closing ? "odi-power-off" : "odi-power-on"}`}
        onMouseDown={() => window.setTimeout(() => inputRef.current?.focus(), 0)}
      >
        <div className="odi-vignette" />

        <div className="odi-line flex h-[38px] items-center justify-between border-b px-6 text-[13px]">
          <span className="odi-glow">O.D.I. // RED DE OPERACIONES</span>
          <span style={{ color: "var(--odi-dim)" }}>{clock}</span>
        </div>

        <div
          className="mx-auto h-[calc(100%-38px-44px)] overflow-hidden px-8 pt-[10vh] text-[clamp(14px,1.05vw,19px)] leading-[1.55]"
          style={{ maxWidth: "min(980px, 94vw)" }}
        >
          <div className="whitespace-pre-wrap break-words">
            {script.slice(0, visible).map((entry, i) => (
              <TermLine
                key={`boot-${i}`}
                entry={entry}
                showResult={phase !== "boot" || !current || i < current.index || current.withResult}
              />
            ))}

            {lines.map((l) => (
              <TermLine key={l.key} entry={l} />
            ))}

            {inputActive ? (
              <p>
                {phase === "exit" ? (
                  <span>SALIR DEL SERVIDOR? [S/N] </span>
                ) : (
                  <>
                    <span className="odi-accent">{promptLabel}:</span> {masked(password)}
                  </>
                )}
                <span className="odi-cursor ml-[2px]" />
              </p>
            ) : phase === "boot" || phase === "verifying" || phase === "waiting" ? (
              <p>
                <span className="odi-cursor" />
              </p>
            ) : null}
            <div ref={endRef} />
          </div>
        </div>

        <div
          className="absolute inset-x-0 bottom-0 flex h-[44px] items-center justify-center gap-10 text-[12px]"
          style={{ color: "var(--odi-dim)" }}
        >
          {phase === "boot" && !blocked && !pending ? (
            <span>CUALQUIER TECLA PARA OMITIR</span>
          ) : inputActive && phase !== "exit" ? (
            <>
              <span>ENTER CONFIRMAR</span>
              <span>ESC SALIR DEL SERVIDOR</span>
            </>
          ) : null}
        </div>

        <form onSubmit={onSubmitForm}>
          <input
            ref={inputRef}
            type="password"
            value={phase === "exit" ? "" : password}
            onChange={(e) => onChange(e.target.value)}
            onKeyDown={onKeyDown}
            onBlur={() => {
              if (inputFocusable) window.setTimeout(() => inputRef.current?.focus(), 0);
            }}
            disabled={!inputFocusable}
            maxLength={MAX_LEN}
            autoComplete="off"
            spellCheck={false}
            aria-label={promptLabel}
            className="absolute h-px w-px opacity-0"
            style={{ left: -9999, top: 0 }}
          />
        </form>
      </div>
    </div>
  );
}
