import { useEffect, useMemo, useState } from "react";
import { requestOdiDoc, type OdiDoc, type OdiFragment, type OdiItem, type OdiSession } from "../odiStore";
import { odiSound } from "../odiSound";
import { RedactedText, ReliabilityBar, sealedNoise, tokenize, tokensLength, useTypewriter } from "./odiText";

function Watermark({ session }: { session: OdiSession }) {
  const mark = `OPERADOR ${session.operator.toUpperCase()} // [${session.clanTag}] // #${session.accountId}`;
  return (
    <div
      className="pointer-events-none absolute inset-0 overflow-hidden select-none"
      aria-hidden
      style={{ opacity: 0.07 }}
    >
      <div
        className="absolute left-[-25%] top-[-25%] flex h-[150%] w-[150%] flex-col justify-around"
        style={{ transform: "rotate(-24deg)" }}
      >
        {Array.from({ length: 9 }, (_, i) => (
          <p key={i} className="whitespace-nowrap text-[15px]">
            {`${mark}    `.repeat(4)}
          </p>
        ))}
      </div>
    </div>
  );
}

function SealedFragment({ docId, fragment, total }: { docId: number; fragment: OdiFragment; total: number }) {
  const noise = useMemo(() => sealedNoise(docId * 31 + fragment.order), [docId, fragment.order]);
  return (
    <section className="odi-line mt-5 border border-dashed p-3">
      <p>
        FRAGMENTO {fragment.order}/{total} :: SELLADO
      </p>
      <div className="mt-2 whitespace-pre text-[12px]" style={{ color: "var(--odi-dim)" }}>
        {noise.join("\n")}
      </div>
      <p className="mt-2 text-[12px]" style={{ color: "var(--odi-dim)" }}>
        SE LIBERA CUANDO TU CLAN OBTIENE LA INTELIGENCIA EN EL TERRENO.
      </p>
    </section>
  );
}

function OpenFragment({ fragment, total }: { fragment: OdiFragment; total: number }) {
  const tokens = useMemo(() => tokenize(fragment.text), [fragment.text]);
  const [imageOk, setImageOk] = useState(true);
  return (
    <section className="odi-line mt-5 border-t pt-3">
      <p>
        FRAGMENTO {fragment.order}/{total}
        {fragment.title ? ` :: ${fragment.title.toUpperCase()}` : ""}
      </p>
      {fragment.image && imageOk ? (
        <div className="odi-line mt-3 border p-1">
          <img
            src={fragment.image}
            alt=""
            className="odi-image block max-h-[560px] w-full object-contain"
            onError={() => setImageOk(false)}
          />
        </div>
      ) : null}
      {fragment.text ? (
        <p className="mt-2 whitespace-pre-wrap leading-relaxed">
          <RedactedText tokens={tokens} limit={tokensLength(tokens)} />
        </p>
      ) : null}
    </section>
  );
}

export default function OdiDocViewer({
  item,
  doc,
  session,
}: {
  item: OdiItem;
  doc: OdiDoc | undefined;
  session: OdiSession;
}) {
  const locked = item.access === "locked";
  const [slow, setSlow] = useState(false);

  const missing = !doc;
  useEffect(() => {
    if (!locked && missing) requestOdiDoc(item.id);
  }, [item.id, locked, missing]);

  const status = locked ? "denied" : doc?.status ?? "loading";

  useEffect(() => {
    if (status !== "loading") {
      setSlow(false);
      return;
    }
    const t = window.setTimeout(() => setSlow(true), 4000);
    return () => window.clearTimeout(t);
  }, [status]);

  const tokens = useMemo(() => tokenize(doc?.body ?? ""), [doc?.body]);
  const total = tokensLength(tokens);
  const typing = useTypewriter(total, status === "streaming" || status === "ready");

  useEffect(() => {
    if (status === "denied") {
      odiSound.denied();
      return;
    }
    if (status !== "loading") return;
    odiSound.seek();
    const t = window.setInterval(odiSound.seek, 420);
    return () => window.clearInterval(t);
  }, [status]);

  useEffect(() => {
    if (typing.shown > 0 && !typing.done) odiSound.typeTick();
  }, [typing.shown, typing.done]);

  if (status === "denied") {
    return (
      <div className="flex h-full flex-col items-center justify-center gap-3 p-6 text-center">
        <p className="text-[22px] tracking-[0.3em]">ACCESO DENEGADO</p>
        <p style={{ color: "var(--odi-dim)" }}>
          {item.code} :: CREDENCIALES INSUFICIENTES PARA [{session.clanTag}]
        </p>
        <p className="max-w-[46ch] text-[12px]" style={{ color: "var(--odi-dim)" }}>
          EL DOCUMENTO SE LIBERA CUANDO TU CLAN CONSIGUE LA INFORMACION, O CUANDO PASA AL ARCHIVO PUBLICO.
        </p>
      </div>
    );
  }

  if (status === "loading" || !doc) {
    return (
      <div className="flex h-full flex-col justify-center gap-3 p-6">
        <p>
          DESCIFRANDO {item.code}
          <span className="odi-cursor ml-1" />
        </p>
        <div className="odi-line odi-progress h-2 overflow-hidden border" />
        {slow ? (
          <button type="button" className="odi-btn self-start" onClick={() => requestOdiDoc(item.id, true)}>
            REINTENTAR
          </button>
        ) : null}
      </div>
    );
  }

  return (
    <div className="relative h-full" onClick={typing.done ? undefined : typing.skip}>
      <Watermark session={session} />
      <div className="odi-scroll relative h-full px-5 py-4 text-[13px]">
        <div className="odi-line grid grid-cols-[auto_1fr] gap-x-4 gap-y-[2px] border-b pb-3">
          <span style={{ color: "var(--odi-dim)" }}>CODIGO</span>
          <span>{doc.code}</span>
          <span style={{ color: "var(--odi-dim)" }}>CLASIFICACION</span>
          <span>{doc.classification || "SIN CLASIFICAR"}</span>
          <span style={{ color: "var(--odi-dim)" }}>FIABILIDAD</span>
          <ReliabilityBar value={doc.reliability} />
          <span style={{ color: "var(--odi-dim)" }}>ACCESO</span>
          <span>{doc.access === "full" ? "COMPLETO" : `PARCIAL (${doc.fragments.filter((f) => f.unlocked).length}/${doc.fragTotal})`}</span>
        </div>

        <h2 className="odi-glow mt-4 text-[17px] uppercase tracking-wide">{doc.title}</h2>

        {doc.body ? (
          <p className="mt-3 whitespace-pre-wrap leading-relaxed">
            <RedactedText tokens={tokens} limit={typing.shown} />
            {!typing.done ? <span className="odi-cursor ml-[1px]" /> : null}
          </p>
        ) : null}

        {typing.done
          ? doc.fragments.map((f) =>
              f.unlocked ? (
                <OpenFragment key={f.order} fragment={f} total={doc.fragTotal} />
              ) : (
                <SealedFragment key={f.order} docId={doc.id} fragment={f} total={doc.fragTotal} />
              )
            )
          : null}

        {typing.done && doc.status === "ready" ? (
          <p className="mt-6 pb-2 text-[12px]" style={{ color: "var(--odi-dim)" }}>
            -- FIN DEL DOCUMENTO --
          </p>
        ) : null}
      </div>
    </div>
  );
}
