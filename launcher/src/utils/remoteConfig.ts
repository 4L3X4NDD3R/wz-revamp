import { invoke } from "@tauri-apps/api";

/**
 * Result of refreshing the remote launcher config (R2: launcher/config.json).
 * The Rust side merges server/download/social values into get_launcher_config;
 * this only carries the fields the UI acts on.
 */
export interface RemoteConfigStatus {
  fresh: boolean;
  min_launcher_version: string | null;
  error: string | null;
}

let pending: Promise<RemoteConfigStatus> | null = null;

/** Fetches the remote config once per launcher session (later calls reuse it). */
export function ensureRemoteConfig(): Promise<RemoteConfigStatus> {
  if (!pending) {
    pending = invoke<RemoteConfigStatus>("refresh_remote_config").catch(
      (e) => ({
        fresh: false,
        min_launcher_version: null,
        error: String(e),
      })
    );
  }
  return pending;
}

/** Compares "1.2.3" style versions. Returns <0 if a<b, 0 if equal, >0 if a>b. */
export function compareVersions(a: string, b: string): number {
  const parse = (v: string) =>
    v
      .trim()
      .replace(/^v/i, "")
      .split(/[.+-]/)
      .slice(0, 3)
      .map((p) => parseInt(p, 10) || 0);
  const pa = parse(a);
  const pb = parse(b);
  for (let i = 0; i < 3; i++) {
    const diff = (pa[i] ?? 0) - (pb[i] ?? 0);
    if (diff !== 0) return diff;
  }
  return 0;
}
