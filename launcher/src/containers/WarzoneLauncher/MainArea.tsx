import { memo, useEffect, useMemo, useState } from "react";
import { StyleSheet, View, Text } from "react-native";
import { ClientFileStatus } from "../../utils/warzoneInstall";
import { sc } from "../../utils/sizeScaler";
import { WZ } from "./theme";

interface MainAreaProps {
  onPlay: () => void;
  isInstalling: boolean;
  clientStatus?: ClientFileStatus;
  clientStatusMessage?: string;
  playStatus?: string;
  downloadPercent?: number | null;
  scriptBlockMessage?: string | null;
  serverName?: string;
  gamemode?: string;
  serverOnline: boolean;
  players: number;
  ping?: number | null;
  playerName: string;
}

/** "WARZONE 2026 | BETA TESTING" -> title "WARZONE 2026", eyebrow "BETA TESTING". */
function splitServerName(name?: string) {
  const parts = (name || "")
    .split("|")
    .map((p) => p.trim())
    .filter(Boolean);
  return {
    title: parts[0] || "WARZONE",
    eyebrow: parts.slice(1).join(" · "),
  };
}

interface CtaState {
  title: string;
  subtitle: string;
  tone: "ready" | "busy" | "error";
  disabled: boolean;
  fill?: number;
}

const MainArea = memo(
  ({
    onPlay,
    isInstalling,
    clientStatus,
    clientStatusMessage,
    playStatus,
    downloadPercent,
    scriptBlockMessage,
    serverName,
    gamemode,
    serverOnline,
    players,
    ping,
    playerName,
  }: MainAreaProps) => {
    const [bgIndex, setBgIndex] = useState(0);
    const slides = WZ.backgroundSlideshow;
    const hero = useMemo(() => splitServerName(serverName), [serverName]);

    useEffect(() => {
      if (slides.length <= 1) return undefined;
      const timer = setInterval(() => {
        setBgIndex((current) => (current + 1) % slides.length);
      }, WZ.backgroundSlideMs);
      return () => clearInterval(timer);
    }, [slides.length]);

    // The button carries the whole client state; nothing repeats it elsewhere.
    const cta: CtaState = useMemo(() => {
      if (isInstalling) {
        const hasPercent =
          typeof downloadPercent === "number" && downloadPercent >= 0;
        return {
          title: hasPercent
            ? `Descargando ${Math.floor(downloadPercent as number)}%`
            : "Preparando",
          subtitle: playStatus || "Un momento…",
          tone: "busy",
          disabled: true,
          fill: hasPercent ? Math.min(100, downloadPercent as number) : undefined,
        };
      }
      switch (clientStatus) {
        case "missing_gta":
          return {
            title: "Instalar",
            subtitle: "Descargar el juego base",
            tone: "ready",
            disabled: false,
          };
        case "error":
          return {
            title: "Reintentar",
            subtitle: "Reparar archivos del juego",
            tone: "error",
            disabled: false,
          };
        case "checking":
        case "syncing":
        case "unknown":
        case undefined:
          return {
            title: "Verificando",
            subtitle: clientStatusMessage || "Revisando archivos…",
            tone: "busy",
            disabled: true,
          };
        default:
          return {
            title: "Jugar",
            subtitle: `Entrar como ${playerName}`,
            tone: "ready",
            disabled: false,
          };
      }
    }, [
      isInstalling,
      downloadPercent,
      playStatus,
      clientStatus,
      clientStatusMessage,
      playerName,
    ]);

    // Short transient messages from the play flow (e.g. "actualiza el launcher").
    const transient = !isInstalling && playStatus ? playStatus : "";

    return (
      <View style={styles.mainArea}>
        {slides.map((src, index) => (
          <div
            key={src}
            className="warzone-bg-layer"
            style={{
              backgroundImage: `url(${src})`,
              opacity: index === bgIndex ? 1 : 0,
              filter: "grayscale(0.35) contrast(1.05)",
            }}
          />
        ))}
        <View style={styles.shade} />

        <View style={styles.content}>
          {hero.eyebrow ? (
            <Text style={styles.eyebrow}>{hero.eyebrow}</Text>
          ) : null}
          <Text style={styles.title} numberOfLines={1}>
            {hero.title}
          </Text>
          {gamemode ? <Text style={styles.mode}>{gamemode}</Text> : null}

          <View style={styles.ctaRow}>
            <div
              role="button"
              aria-disabled={cta.disabled}
              className={`wz-cta wz-cta-${cta.tone}`}
              onClick={cta.disabled ? undefined : onPlay}
            >
              {cta.fill !== undefined ? (
                <div className="wz-cta-fill" style={{ width: `${cta.fill}%` }} />
              ) : null}
              <span className="wz-cta-title">{cta.title}</span>
              <span className="wz-cta-sub">{cta.subtitle}</span>
            </div>

            <View style={styles.aside}>
              {transient ? (
                <Text style={styles.asideText}>{transient}</Text>
              ) : serverOnline ? (
                <>
                  <Text style={styles.asideStrong}>
                    {players} jugando ahora
                  </Text>
                  {ping != null ? (
                    <Text style={styles.asideText}>Ping {ping} ms</Text>
                  ) : null}
                </>
              ) : (
                <>
                  <Text style={styles.asideText}>El servidor no responde.</Text>
                  <Text style={styles.asideText}>
                    Revisá el Discord por mantenimiento.
                  </Text>
                </>
              )}
            </View>
          </View>

          {cta.tone === "error" && clientStatusMessage ? (
            <View style={styles.notice}>
              <Text style={styles.noticeText}>{clientStatusMessage}</Text>
            </View>
          ) : null}

          {scriptBlockMessage ? (
            <View style={styles.notice}>
              <Text style={styles.noticeTitle}>Scripts no autorizados</Text>
              <Text style={styles.noticeText}>{scriptBlockMessage}</Text>
            </View>
          ) : null}
        </View>
      </View>
    );
  }
);

const styles = StyleSheet.create({
  mainArea: {
    flex: 1,
    height: "100%",
    backgroundColor: WZ.ink,
    overflow: "hidden",
    position: "relative",
  },
  shade: {
    ...StyleSheet.absoluteFillObject,
    zIndex: 1,
    // @ts-ignore web-only gradient
    backgroundImage:
      "linear-gradient(90deg, rgba(15,18,13,.94) 0%, rgba(15,18,13,.75) 45%, rgba(15,18,13,.25) 100%), linear-gradient(0deg, rgba(15,18,13,.95) 0%, rgba(15,18,13,0) 55%)",
  },
  content: {
    position: "absolute",
    left: sc(48),
    right: sc(48),
    bottom: sc(44),
    zIndex: 2,
  },
  eyebrow: {
    fontSize: sc(12),
    fontWeight: "600",
    color: WZ.amber,
    letterSpacing: sc(1.4),
    textTransform: "uppercase",
    marginBottom: sc(10),
  },
  title: {
    // @ts-ignore
    fontFamily: WZ.display,
    fontSize: sc(104),
    lineHeight: sc(90),
    letterSpacing: sc(1),
    color: WZ.cream,
  },
  mode: {
    fontSize: sc(15),
    color: WZ.creamDim,
    marginTop: sc(14),
    maxWidth: sc(460),
    lineHeight: sc(22),
  },
  ctaRow: {
    marginTop: sc(28),
    flexDirection: "row",
    alignItems: "center",
    gap: sc(22),
  },
  aside: {
    gap: sc(2),
  },
  asideStrong: {
    fontSize: sc(13),
    fontWeight: "600",
    color: WZ.cream,
  },
  asideText: {
    fontSize: sc(13),
    color: WZ.creamDim,
    maxWidth: sc(260),
  },
  notice: {
    marginTop: sc(18),
    maxWidth: sc(520),
    borderLeftWidth: 2,
    borderLeftColor: WZ.red,
    paddingLeft: sc(12),
    paddingVertical: sc(2),
  },
  noticeTitle: {
    fontSize: sc(13),
    fontWeight: "600",
    color: WZ.cream,
    marginBottom: sc(4),
  },
  noticeText: {
    fontSize: sc(13),
    lineHeight: sc(19),
    color: WZ.creamDim,
    // @ts-ignore
    whiteSpace: "pre-line",
  },
});

MainArea.displayName = "MainArea";

export default MainArea;
