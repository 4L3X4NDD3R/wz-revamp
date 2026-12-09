import { useEffect, useRef, useState } from "react";
import type { OdiItem, OdiSession } from "../odiStore";
import { statusGlyph } from "./OdiFolder";
import { odiSound } from "../odiSound";

type Line = { key: number; text: string; dim?: boolean };

const FOLDER_ALIASES: Record<string, OdiItem["group"]> = {
  lore: "lore",
  expediente: "lore",
  docs: "intel",
  documentos: "intel",
  intel: "intel",
  tx: "signal",
  transmisiones: "signal",
  archivo: "archive",
  archive: "archive",
};

const HELP = [
  "COMANDOS DISPONIBLES:",
  "  help               muestra esta ayuda",
  "  ls [carpeta]       lista documentos (lore, docs, tx, archivo)",
  "  open <codigo|id>   abre un documento",
  "  whoami             datos del operador",
  "  date               fecha y hora del sistema",
  "  clear              limpia la pantalla",
  "  exit               apaga la terminal",
];

export default function OdiConsole({
  session,
  items,
  focused,
  onOpenDoc,
  onExit,
}: {
  session: OdiSession;
  items: OdiItem[];
  focused: boolean;
  onOpenDoc: (item: OdiItem) => void;
  onExit: () => void;
}) {
  const seq = useRef(0);
  const mk = (text: string, dim = false): Line => ({ key: ++seq.current, text, dim });
  const [lines, setLines] = useState<Line[]>(() => [
    mk("ODI SHELL 2.71 :: ESCRIBE 'help' PARA VER LOS COMANDOS", true),
  ]);
  const [input, setInput] = useState("");
  const [history, setHistory] = useState<string[]>([]);
  const [histIdx, setHistIdx] = useState(-1);
  const inputRef = useRef<HTMLInputElement>(null);
  const endRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (focused) inputRef.current?.focus();
  }, [focused]);

  useEffect(() => {
    endRef.current?.scrollIntoView({ block: "end" });
  }, [lines]);

  const run = (raw: string) => {
    const cmdline = raw.trim();
    const out: Line[] = [mk(`odi> ${cmdline}`)];
    const [cmd = "", ...args] = cmdline.split(/\s+/);
    const arg = args.join(" ");

    switch (cmd.toLowerCase()) {
      case "":
        break;
      case "help":
        HELP.forEach((h) => out.push(mk(h)));
        break;
      case "ls": {
        const group = arg ? FOLDER_ALIASES[arg.toLowerCase()] : undefined;
        if (arg && !group) {
          out.push(mk(`ls: carpeta desconocida '${arg}'`));
          break;
        }
        const rows = items.filter((i) => !group || i.group === group);
        if (rows.length === 0) out.push(mk("(vacio)", true));
        rows.forEach((i) =>
          out.push(
            mk(
              `${statusGlyph(i)} ${i.code.padEnd(10, " ")} ${
                i.access === "locked" ? "CIFRADO" : i.title
              }`
            )
          )
        );
        break;
      }
      case "open":
      case "cat": {
        if (!arg) {
          out.push(mk("uso: open <codigo|id>"));
          break;
        }
        const q = arg.toUpperCase();
        const item = items.find((i) => i.code.toUpperCase() === q || String(i.id) === arg);
        if (!item) out.push(mk(`open: no existe '${arg}'`));
        else {
          out.push(mk(`abriendo ${item.code}...`, true));
          onOpenDoc(item);
        }
        break;
      }
      case "whoami":
        out.push(mk(`operador: ${session.operator}`));
        out.push(mk(`clan:     [${session.clanTag}]`));
        out.push(mk(`sesion:   #${session.accountId}`));
        out.push(mk(`estado:   ${session.seasonLabel} / ${session.chapterLabel}`));
        break;
      case "date":
        out.push(mk(new Date().toLocaleString("es-AR")));
        break;
      case "clear":
        setLines([]);
        return;
      case "exit":
      case "logout":
        onExit();
        return;
      default:
        out.push(mk(`comando no reconocido: ${cmd}`));
    }
    setLines((prev) => [...prev, ...out].slice(-300));
  };

  return (
    <div
      className="flex h-full flex-col px-3 py-2 text-[13px]"
      onMouseDown={() => window.setTimeout(() => inputRef.current?.focus(), 0)}
    >
      <div className="odi-scroll min-h-0 flex-1 whitespace-pre-wrap">
        {lines.map((l) => (
          <div key={l.key} style={l.dim ? { color: "var(--odi-dim)" } : undefined}>
            {l.text || "\u00a0"}
          </div>
        ))}
        <div ref={endRef} />
      </div>
      <form
        className="flex items-center gap-2 pt-1"
        onSubmit={(e) => {
          e.preventDefault();
          if (input.trim()) setHistory((h) => [...h, input].slice(-30));
          setHistIdx(-1);
          run(input);
          setInput("");
        }}
      >
        <span className="odi-accent">odi&gt;</span>
        <input
          ref={inputRef}
          value={input}
          onChange={(e) => setInput(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === "Enter") odiSound.enter();
            else if (e.key.length === 1 || e.key === "Backspace") odiSound.key();

            if (e.key === "ArrowUp" && history.length) {
              e.preventDefault();
              const idx = histIdx < 0 ? history.length - 1 : Math.max(0, histIdx - 1);
              setHistIdx(idx);
              setInput(history[idx]);
            } else if (e.key === "ArrowDown" && histIdx >= 0) {
              e.preventDefault();
              const idx = histIdx + 1;
              if (idx >= history.length) {
                setHistIdx(-1);
                setInput("");
              } else {
                setHistIdx(idx);
                setInput(history[idx]);
              }
            }
          }}
          spellCheck={false}
          autoComplete="off"
          maxLength={80}
          className="min-w-0 flex-1 bg-transparent outline-none"
          style={{ color: "var(--odi-fg)", caretColor: "var(--odi-fg)" }}
        />
      </form>
    </div>
  );
}
