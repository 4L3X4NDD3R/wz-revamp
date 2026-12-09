import { useEffect, useState } from "react";
import { useCef } from "@shared/CefProvider";

/**
 * Letterbox + subtitles for season cinematics. Camera runs in Pawn;
 * this view never takes input.
 */
export default function CinematicOverlay({ title }: { title: string }) {
  const { on, off } = useCef();
  const [bars, setBars] = useState(false);
  const [subtitle, setSubtitle] = useState("");
  const [subVisible, setSubVisible] = useState(false);
  const [showTitle, setShowTitle] = useState(true);

  useEffect(() => {
    const raf = requestAnimationFrame(() => setBars(true));
    const t = window.setTimeout(() => setShowTitle(false), 3200);
    return () => {
      cancelAnimationFrame(raf);
      window.clearTimeout(t);
    };
  }, []);

  useEffect(() => {
    const onSub = (text: unknown) => {
      const value = String(text ?? "");
      setSubVisible(value !== "");
      if (value) setSubtitle(value);
    };
    on("cine:sub", onSub);
    return () => off("cine:sub", onSub);
  }, [on, off]);

  return (
    <div className="pointer-events-none fixed inset-0 select-none" aria-hidden>
      <div
        className="cine-bar absolute left-0 right-0 top-0 h-[12vh]"
        style={{ transform: bars ? "translateY(0)" : "translateY(-100%)" }}
      />
      <div
        className="cine-bar absolute bottom-0 left-0 right-0 h-[12vh]"
        style={{ transform: bars ? "translateY(0)" : "translateY(100%)" }}
      />

      {title ? (
        <div
          className="absolute left-[6vw] top-[16vh] transition-opacity duration-700"
          style={{ opacity: showTitle && bars ? 1 : 0 }}
        >
          <p className="font-wz-display text-[14px] tracking-[0.5em] text-[#c8b560]">TEMPORADA</p>
          <p className="font-wz-display text-[46px] leading-none tracking-wide text-[#f5f5dc]">{title}</p>
        </div>
      ) : null}

      <div className="absolute bottom-[15vh] left-0 right-0 flex justify-center px-[10vw]">
        <p
          className="cine-sub max-w-[70ch] text-center text-[22px] leading-snug text-[#f5f5dc]"
          style={{ opacity: subVisible ? 1 : 0, transform: subVisible ? "translateY(0)" : "translateY(6px)" }}
        >
          {subtitle}
        </p>
      </div>
    </div>
  );
}
