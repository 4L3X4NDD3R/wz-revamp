import type { RowDataPacket } from "mysql2";
import { getPool } from "./db";
import type { TopsData } from "./types";

export type { TopCategory, TopRow, TopsData } from "./types";

const CACHE_TTL_MS = 45_000;

type CacheEntry = {
  expiresAt: number;
  value: TopsData;
};

let cache: CacheEntry | null = null;

interface KillRow extends RowDataPacket {
  name: string;
  kills: number;
  deaths: number;
}

interface NamedValueRow extends RowDataPacket {
  name: string;
  captures?: number;
  score?: number;
  money?: number;
  playtime?: number;
}

async function loadTopsFromDb(): Promise<TopsData> {
  const pool = getPool();

  const [killsRows] = await pool.query<KillRow[]>(
    "SELECT name, kills, deaths FROM users ORDER BY kills DESC, deaths ASC LIMIT 10"
  );
  const [capturesRows] = await pool.query<NamedValueRow[]>(
    "SELECT name, captures FROM users ORDER BY captures DESC LIMIT 10"
  );
  const [scoreRows] = await pool.query<NamedValueRow[]>(
    "SELECT name, score FROM users ORDER BY score DESC LIMIT 10"
  );
  const [moneyRows] = await pool.query<NamedValueRow[]>(
    "SELECT name, money FROM users ORDER BY money DESC LIMIT 10"
  );
  const [playtimeRows] = await pool.query<NamedValueRow[]>(
    "SELECT name, playtime FROM users ORDER BY playtime DESC LIMIT 10"
  );

  return {
    kills: killsRows.map((r) => ({
      name: r.name,
      value: Number(r.kills) || 0,
      deaths: Number(r.deaths) || 0,
    })),
    captures: capturesRows.map((r) => ({
      name: r.name,
      value: Number(r.captures) || 0,
    })),
    score: scoreRows.map((r) => ({
      name: r.name,
      value: Number(r.score) || 0,
    })),
    money: moneyRows.map((r) => ({
      name: r.name,
      value: Number(r.money) || 0,
    })),
    playtime: playtimeRows.map((r) => ({
      name: r.name,
      value: Number(r.playtime) || 0,
    })),
  };
}

export async function getTops(bypassCache = false): Promise<TopsData> {
  const now = Date.now();
  if (!bypassCache && cache && cache.expiresAt > now) {
    return cache.value;
  }
  const value = await loadTopsFromDb();
  cache = { value, expiresAt: now + CACHE_TTL_MS };
  return value;
}
