import { useMemo, useState } from "react";
import type { OdiGroup, OdiItem } from "../odiStore";
import { odiSound } from "../odiSound";

const EMPTY_TEXT: Record<OdiGroup, string> = {
  lore: "EXPEDIENTE VACIO.",
  intel: "SIN DOCUMENTOS. LA INTELIGENCIA SE OBTIENE EN EL TERRENO.",
  signal: "SIN TRANSMISIONES. INTERCEPTA LAS ANTENAS DEL TERRENO.",
  archive: "EL ARCHIVO PUBLICO ESTA VACIO.",
};

export function statusGlyph(item: OdiItem): string {
  const [open, close] = item.group === "signal" ? ["(", ")"] : ["[", "]"];
  if (item.access === "locked") return `${open}#${close}`;
  if (item.access === "partial") return `${open}~${close}`;
  return item.seen ? `${open} ${close}` : `${open}*${close}`;
}

function Row({
  item,
  selected,
  onSelect,
  onOpen,
}: {
  item: OdiItem;
  selected: boolean;
  onSelect: () => void;
  onOpen: () => void;
}) {
  const locked = item.access === "locked";
  return (
    <button
      type="button"
      className="odi-row grid w-full cursor-default grid-cols-[3.2em_7.5em_1fr_9em_3.5em] gap-x-3 px-2 py-[3px] text-left"
      data-selected={selected}
      onClick={() => {
        if (!selected) odiSound.select();
        onSelect();
      }}
      onDoubleClick={onOpen}
      onKeyDown={(e) => {
        if (e.key === "Enter") onOpen();
      }}
    >
      <span
        className={!locked && !item.seen ? "odi-accent" : undefined}
        style={item.seen && !locked ? { color: "var(--odi-dim)" } : undefined}
      >
        {statusGlyph(item)}
      </span>
      <span className="truncate">{item.code}</span>
      <span className="truncate" style={locked ? { color: "var(--odi-dim)" } : undefined}>
        {locked ? "\u2588\u2588\u2588\u2588\u2588\u2588\u2588\u2588 CIFRADO" : item.title}
        {item.exclusive ? <span style={{ color: "var(--odi-dim)" }}> // {item.exclusive}</span> : null}
      </span>
      <span className="truncate">{item.classification}</span>
      <span className="text-right">{locked ? "--" : `${item.reliability}%`}</span>
    </button>
  );
}

export default function OdiFolder({
  group,
  items,
  loading,
  onOpenDoc,
}: {
  group: OdiGroup;
  items: OdiItem[];
  loading: boolean;
  onOpenDoc: (item: OdiItem) => void;
}) {
  const [selected, setSelected] = useState<number | null>(null);
  const list = useMemo(() => items.filter((i) => i.group === group), [items, group]);

  const sections = useMemo(() => {
    if (group !== "archive") return [{ name: "", rows: list }];
    const map = new Map<string, OdiItem[]>();
    for (const it of list) {
      const rows = map.get(it.seasonName) ?? [];
      rows.push(it);
      map.set(it.seasonName, rows);
    }
    return [...map.entries()].map(([name, rows]) => ({ name, rows }));
  }, [group, list]);

  const unseen = list.filter((i) => i.access !== "locked" && !i.seen).length;

  return (
    <div className="flex h-full flex-col text-[13px]">
      <div
        className="odi-line grid grid-cols-[3.2em_7.5em_1fr_9em_3.5em] gap-x-3 border-b px-2 py-1"
        style={{ color: "var(--odi-dim)" }}
      >
        <span>EST</span>
        <span>CODIGO</span>
        <span>TITULO</span>
        <span>CLASIF.</span>
        <span className="text-right">FIAB.</span>
      </div>

      <div className="odi-scroll min-h-0 flex-1 py-1">
        {loading && list.length === 0 ? (
          <p className="px-2 py-3">
            LEYENDO INDICE<span className="odi-cursor ml-1" />
          </p>
        ) : list.length === 0 ? (
          <p className="px-2 py-3" style={{ color: "var(--odi-dim)" }}>
            {EMPTY_TEXT[group]}
          </p>
        ) : (
          sections.map((section) => (
            <div key={section.name || "main"}>
              {section.name ? (
                <p className="px-2 pb-1 pt-2" style={{ color: "var(--odi-dim)" }}>
                  == {section.name.toUpperCase()} ==
                </p>
              ) : null}
              {section.rows.map((item) => (
                <Row
                  key={item.id}
                  item={item}
                  selected={selected === item.id}
                  onSelect={() => setSelected(item.id)}
                  onOpen={() => onOpenDoc(item)}
                />
              ))}
            </div>
          ))
        )}
      </div>

      <div
        className="odi-line flex justify-between border-t px-2 py-1 text-[12px]"
        style={{ color: "var(--odi-dim)" }}
      >
        <span>
          {list.length} OBJETO(S) {unseen > 0 ? `// ${unseen} SIN LEER` : ""}
        </span>
        <span>
          {group === "signal" ? "(*) NUEVA (~) PARCIAL (#) CIFRADA" : "[*] NUEVO [~] PARCIAL [#] CIFRADO"}
        </span>
      </div>
    </div>
  );
}
