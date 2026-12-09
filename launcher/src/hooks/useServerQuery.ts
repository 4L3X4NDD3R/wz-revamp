import { useCallback, useEffect, useRef, useState } from "react";
import {
  DirectQueryResult,
  DEFAULT_QUERY_RESULT,
  queryServerDirect,
} from "../utils/query";

const INFO_POLL_MS = 10000;
const PING_POLL_MS = 5000;

export function useServerQuery(
  ip: string | undefined,
  port: number | undefined,
  enabled: boolean
) {
  const [state, setState] = useState<DirectQueryResult>(DEFAULT_QUERY_RESULT);
  const stateRef = useRef(state);

  useEffect(() => {
    stateRef.current = state;
  }, [state]);

  const queryInfo = useCallback(async () => {
    if (!ip || !port) return;

    const result = await queryServerDirect(ip, port, {
      info: true,
      extraInfo: true,
      players: true,
      rules: false,
      ping: false,
    });

    setState((prev) => ({
      ...prev,
      online: result.online,
      players: result.online ? result.players : 0,
      maxPlayers: result.online
        ? result.maxPlayers || prev.maxPlayers
        : prev.maxPlayers,
      playerList: result.online ? result.playerList : [],
      hostname: result.online ? result.hostname || prev.hostname : prev.hostname,
      gamemode: result.online ? result.gamemode || prev.gamemode : prev.gamemode,
      queryError: result.queryError ?? false,
      bannerDark: result.bannerDark ?? prev.bannerDark,
      bannerLight: result.bannerLight ?? prev.bannerLight,
      logo: result.logo ?? prev.logo,
      discord: result.discord ?? prev.discord,
    }));
  }, [ip, port]);

  const queryPing = useCallback(async () => {
    if (!ip || !port) return;

    const result = await queryServerDirect(ip, port, {
      info: false,
      extraInfo: false,
      players: false,
      rules: false,
      ping: true,
    });

    if (result.ping != null) {
      setState((prev) => ({ ...prev, ping: result.ping }));
    }
  }, [ip, port]);

  useEffect(() => {
    if (!enabled || !ip || !port) return;

    queryInfo();
    queryPing();

    const infoInterval = setInterval(queryInfo, INFO_POLL_MS);
    const pingInterval = setInterval(queryPing, PING_POLL_MS);

    return () => {
      clearInterval(infoInterval);
      clearInterval(pingInterval);
    };
  }, [enabled, ip, port, queryInfo, queryPing]);

  const reset = useCallback(() => {
    setState(DEFAULT_QUERY_RESULT);
  }, []);

  return { ...state, reset, refresh: queryInfo };
}
