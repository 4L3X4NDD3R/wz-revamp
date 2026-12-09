import { useEffect, useMemo, useState } from "react";

export type ToastPayload = {
  name: string;
  clanTag: string;
  clanSlug: string;
  clanColor: string;
  score: number;
  bannerKey: string;
  durationMs: number;
};

export function parseToastPayload(raw: string): ToastPayload | null {
  const parts = String(raw ?? "").split("|");
  if (parts.length < 7) return null;
  const score = Number.parseInt(parts[4], 10);
  const durationMs = Number.parseInt(parts[6], 10);
  return {
    name: parts[0] || "Unknown",
    clanTag: parts[1] || "",
    clanSlug: parts[2] || "",
    clanColor: parts[3] || "444444",
    score: Number.isFinite(score) ? score : 0,
    bannerKey: parts[5] || "warzone",
    durationMs: Number.isFinite(durationMs) && durationMs > 0 ? durationMs : 2800,
  };
}

function ClanBadge({
  tag,
  slug,
  color,
  size = 72,
  showTag = false,
}: {
  tag: string;
  slug: string;
  color: string;
  size?: number;
  showTag?: boolean;
}) {
  const [failed, setFailed] = useState(!slug);

  useEffect(() => {
    setFailed(!slug);
  }, [slug]);

  const tagColor = `#${color.replace(/^#/, "")}`;
  const label = (tag || "").trim();

  const badge =
    !failed && slug ? (
      <div
        style={{
          width: size,
          height: size,
          flexShrink: 0,
          background: "transparent",
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
        }}
      >
        <img
          src={`./calling-cards/clans/${slug}.png?v=2`}
          alt={tag || slug}
          width={size}
          height={size}
          onError={() => setFailed(true)}
          style={{
            width: size,
            height: size,
            objectFit: "contain",
            backgroundColor: "transparent",
            background: "none",
            border: "none",
            outline: "none",
            display: "block",
          }}
        />
      </div>
    ) : (
      <div
        style={{
          width: size,
          height: size,
          borderRadius: 4,
          background: tagColor,
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          fontSize: Math.max(11, size * 0.22),
          fontWeight: 700,
          color: "#fff",
          letterSpacing: "0.04em",
          textTransform: "uppercase",
          boxShadow: "inset 0 0 0 1px rgba(255,255,255,0.2)",
          flexShrink: 0,
        }}
      >
        {(label || "?").slice(0, 4)}
      </div>
    );

  if (!showTag) return badge;

  return (
    <div
      style={{
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        justifyContent: "center",
        gap: 6,
        width: size,
        flexShrink: 0,
      }}
    >
      {badge}
      {label ? (
        <span
          style={{
            color: tagColor,
            fontSize: 12,
            fontWeight: 800,
            letterSpacing: "0.14em",
            textTransform: "uppercase",
            lineHeight: 1,
            textAlign: "center",
            textShadow: "0 1px 2px rgba(0,0,0,0.85)",
            maxWidth: size + 12,
            overflow: "hidden",
            textOverflow: "ellipsis",
            whiteSpace: "nowrap",
          }}
        >
          {label}
        </span>
      ) : null}
    </div>
  );
}

type BannerExt = "gif" | "png" | "webp";

function BannerImage({ bannerKey, width }: { bannerKey: string; width?: number }) {
  const [ext, setExt] = useState<BannerExt>("gif");
  const src = `./calling-cards/banners/${bannerKey}.${ext}`;

  useEffect(() => {
    setExt("gif");
  }, [bannerKey]);

  return (
    <div
      style={{
        width: width ?? "100%",
        flex: width ? undefined : 1,
        minWidth: 0,
        aspectRatio: "4 / 1",
        overflow: "hidden",
        background: "rgba(0,0,0,0.35)",
      }}
    >
      <img
        src={src}
        alt={bannerKey}
        onError={() => {
          if (ext === "gif") setExt("png");
          else if (ext === "png") setExt("webp");
        }}
        style={{
          width: "100%",
          height: "100%",
          objectFit: "cover",
          objectPosition: "center",
          display: "block",
        }}
      />
    </div>
  );
}

export default function CallingCardToast({ payload }: { payload: string }) {
  const data = useMemo(() => parseToastPayload(payload), [payload]);
  const [visible, setVisible] = useState(false);

  useEffect(() => {
    setVisible(false);
    const id = requestAnimationFrame(() => setVisible(true));
    return () => cancelAnimationFrame(id);
  }, [payload]);

  if (!data) return null;

  const badgeSize = 76;

  return (
    <div
      className="pointer-events-none"
      style={{
        position: "fixed",
        left: 0,
        right: 0,
        bottom: "6%",
        zIndex: 80,
        display: "flex",
        justifyContent: "center",
        paddingLeft: 16,
        paddingRight: 16,
        boxSizing: "border-box",
        opacity: visible ? 1 : 0,
        transform: visible ? "translateY(0)" : "translateY(14px)",
        transition: "opacity 180ms ease, transform 220ms ease",
      }}
    >
      <div
        style={{
          width: 720,
          maxWidth: "100%",
          background: "rgba(15, 18, 13, 0.94)",
          border: "1px solid #262c21",
          boxShadow: "0 18px 56px rgba(0,0,0,0.6)",
          backdropFilter: "blur(10px)",
          overflow: "hidden",
        }}
      >
        {/* Header: MATADO POR centered horizontally + vertically */}
        <div
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            height: 44,
            paddingLeft: 20,
            paddingRight: 20,
            background: "#161a13",
            borderBottom: "1px solid #262c21",
            boxSizing: "border-box",
            textAlign: "center",
          }}
        >
          <div
            style={{
              display: "inline-flex",
              alignItems: "center",
              justifyContent: "center",
              lineHeight: 1,
              fontSize: 16,
              letterSpacing: "0.03em",
            }}
          >
            <span style={{ color: "#a9a593", lineHeight: 1 }}>Te eliminó</span>
            <span
              style={{
                color: "#c0574a",
                fontWeight: 600,
                marginLeft: 10,
                lineHeight: 1,
              }}
            >
              {data.name}
            </span>
          </div>
        </div>

        {/* Body: badge+tag | banner grows | score pinned right */}
        <div
          style={{
            display: "grid",
            gridTemplateColumns: `${badgeSize + 8}px minmax(0, 1fr) 96px`,
            alignItems: "center",
            columnGap: 18,
            paddingTop: 16,
            paddingBottom: 16,
            paddingLeft: 18,
            paddingRight: 18,
            boxSizing: "border-box",
          }}
        >
          <ClanBadge
            tag={data.clanTag}
            slug={data.clanSlug}
            color={data.clanColor}
            size={badgeSize}
            showTag
          />
          <BannerImage bannerKey={data.bannerKey} />
          <div
            style={{
              display: "flex",
              flexDirection: "column",
              alignItems: "center",
              justifyContent: "center",
              justifySelf: "end",
              width: 96,
            }}
          >
            <span
              style={{
                fontFamily: '"Bebas Neue", Impact, sans-serif',
                fontSize: 44,
                fontWeight: 400,
                color: "#e6dfc8",
                lineHeight: 1,
                fontVariantNumeric: "tabular-nums",
                textAlign: "center",
                width: "100%",
              }}
            >
              {data.score}
            </span>
            <span
              style={{
                marginTop: 5,
                fontSize: 12,
                color: "#75776a",
                textAlign: "center",
                width: "100%",
              }}
            >
              Score
            </span>
          </div>
        </div>
      </div>
    </div>
  );
}

export { ClanBadge, BannerImage };
