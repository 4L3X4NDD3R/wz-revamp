import { ClientFileStatus } from "../../utils/warzoneInstall";

export interface HeroTitleParts {
  title: string;
  badge?: string;
}

export function parseServerHeroTitle(serverName?: string): HeroTitleParts {
  if (!serverName?.trim()) {
    return { title: "WARZONE" };
  }

  const segments = serverName
    .split("|")
    .map((part) => part.trim())
    .filter(Boolean);

  const first = segments[0] || serverName.trim();
  const warzoneMatch = first.match(/^WARZONE\s*(.*)?$/i);

  if (warzoneMatch) {
    const tail = warzoneMatch[1]?.trim();
    const badgeParts = [tail, ...segments.slice(1)].filter(Boolean);
    return {
      title: "WARZONE",
      badge: badgeParts.length
        ? badgeParts
            .join(" · ")
            .toLowerCase()
            .replace(/\b\w/g, (char) => char.toUpperCase())
        : undefined,
    };
  }

  return {
    title: first.toUpperCase(),
    badge: segments.slice(1).join(" · ") || undefined,
  };
}

export function isDefaultPlayerName(name: string | undefined | null): boolean {
  const trimmed = (name || "").trim();
  return trimmed.length === 0 || trimmed.toLowerCase() === "jugador";
}

export type ServerReachability = "online" | "offline" | "unreachable";

export function getServerReachability(
  online: boolean,
  queryError: boolean
): ServerReachability {
  if (queryError) return "unreachable";
  if (online) return "online";
  return "offline";
}

export function getServerStatusLabel(
  reachability: ServerReachability,
  players: number,
  maxPlayers: number
): string {
  switch (reachability) {
    case "online":
      return `EN LINEA · ${players}/${maxPlayers}`;
    case "unreachable":
      return "SIN RESPUESTA";
    default:
      return "FUERA DE LINEA";
  }
}

export function getServerStatusHint(
  reachability: ServerReachability
): string | undefined {
  if (reachability === "unreachable") {
    return "no se pudo consultar el servidor";
  }
  return undefined;
}

export function getGtaInstallLabel(
  gtaPath: string | undefined,
  clientStatus?: ClientFileStatus
): string {
  if (!gtaPath) return "Sin instalar — pulsa INSTALAR";
  if (clientStatus === "ready") return "GTA Warzone listo";
  if (clientStatus === "missing_gta") return "Falta instalar el juego base";
  return "Pulsa INSTALAR para preparar el juego";
}
