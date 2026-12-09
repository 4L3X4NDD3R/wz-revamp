import dgram from "node:dgram";
import type { OnlinePlayer, ServerInfo, ServerStatus } from "./samp-query-types";

export type { OnlinePlayer, ServerInfo, ServerStatus } from "./samp-query-types";

const QUERY_TIMEOUT_MS = 2500;
const CACHE_TTL_MS = 12_000;

type CacheEntry = {
  expiresAt: number;
  value: ServerStatus;
};

let cache: CacheEntry | null = null;

function readU16LE(buf: Buffer, offset: number): number {
  return buf.readUInt16LE(offset);
}

function readU32LE(buf: Buffer, offset: number): number {
  return buf.readUInt32LE(offset);
}

function readI32LE(buf: Buffer, offset: number): number {
  return buf.readInt32LE(offset);
}

function decodeString(buf: Buffer): string {
  return buf.toString("latin1").replace(/\0/g, "");
}

function buildPacket(ip: string, port: number, type: "i" | "c"): Buffer {
  const octets = ip.split(".").map((part) => Number(part));
  if (octets.length !== 4 || octets.some((n) => !Number.isInteger(n) || n < 0 || n > 255)) {
    throw new Error(`invalid ipv4: ${ip}`);
  }
  const packet = Buffer.alloc(11);
  packet.write("SAMP", 0, 4, "ascii");
  packet[4] = octets[0]!;
  packet[5] = octets[1]!;
  packet[6] = octets[2]!;
  packet[7] = octets[3]!;
  packet.writeUInt16LE(port & 0xffff, 8);
  packet[10] = type.charCodeAt(0);
  return packet;
}

function parseInfoPayload(payload: Buffer): ServerInfo {
  let offset = 0;
  const password = payload.readInt8(offset) !== 0;
  offset += 1;
  const players = readU16LE(payload, offset);
  offset += 2;
  const maxPlayers = readU16LE(payload, offset);
  offset += 2;

  const hostnameLen = readU32LE(payload, offset);
  offset += 4;
  const hostname = decodeString(payload.subarray(offset, offset + hostnameLen));
  offset += hostnameLen;

  const gamemodeLen = readU32LE(payload, offset);
  offset += 4;
  const gamemode = decodeString(payload.subarray(offset, offset + gamemodeLen));
  offset += gamemodeLen;

  const languageLen = readU32LE(payload, offset);
  offset += 4;
  const language = decodeString(payload.subarray(offset, offset + languageLen));

  return { password, players, maxPlayers, hostname, gamemode, language };
}

function parsePlayersPayload(payload: Buffer): OnlinePlayer[] {
  let offset = 0;
  const count = readU16LE(payload, offset);
  offset += 2;
  const players: OnlinePlayer[] = [];

  for (let i = 0; i < count; i++) {
    const nameLen = payload.readUInt8(offset);
    offset += 1;
    const name = decodeString(payload.subarray(offset, offset + nameLen));
    offset += nameLen;
    const score = readI32LE(payload, offset);
    offset += 4;
    players.push({ name, score });
  }

  return players;
}

async function resolveIpv4(host: string): Promise<string> {
  if (/^\d{1,3}(\.\d{1,3}){3}$/.test(host)) {
    return host;
  }
  const dns = await import("node:dns/promises");
  const results = await dns.lookup(host, { family: 4, all: true });
  const first = results[0]?.address;
  if (!first) {
    throw new Error(`no ipv4 for host: ${host}`);
  }
  return first;
}

function udpQuery(ip: string, port: number, type: "i" | "c"): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    const socket = dgram.createSocket("udp4");
    const packet = buildPacket(ip, port, type);
    let settled = false;

    const finish = (err?: Error, data?: Buffer) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      socket.close();
      if (err) reject(err);
      else resolve(data!);
    };

    const timer = setTimeout(() => finish(new Error("query timeout")), QUERY_TIMEOUT_MS);

    socket.on("error", (err) => finish(err));
    socket.on("message", (msg) => {
      if (msg.length < 11 || msg[10] !== type.charCodeAt(0)) {
        finish(new Error("invalid query response"));
        return;
      }
      finish(undefined, msg.subarray(11));
    });

    socket.send(packet, port, ip, (err) => {
      if (err) finish(err);
    });
  });
}

async function queryServerLive(host: string, port: number): Promise<ServerStatus> {
  const ip = await resolveIpv4(host);
  const [infoPayload, playersPayload] = await Promise.all([
    udpQuery(ip, port, "i"),
    udpQuery(ip, port, "c"),
  ]);

  return {
    online: true,
    info: parseInfoPayload(infoPayload),
    players: parsePlayersPayload(playersPayload),
    queriedAt: Date.now(),
  };
}

export async function getServerStatus(options?: {
  host?: string;
  port?: number;
  bypassCache?: boolean;
}): Promise<ServerStatus> {
  const host = options?.host ?? process.env.OMP_HOST ?? "127.0.0.1";
  const port = options?.port ?? Number(process.env.OMP_PORT ?? 7777);
  const now = Date.now();

  if (!options?.bypassCache && cache && cache.expiresAt > now) {
    return cache.value;
  }

  try {
    const value = await queryServerLive(host, port);
    cache = { value, expiresAt: now + CACHE_TTL_MS };
    return value;
  } catch {
    const offline: ServerStatus = {
      online: false,
      info: null,
      players: [],
      queriedAt: now,
    };
    cache = { value: offline, expiresAt: now + Math.min(CACHE_TTL_MS, 5000) };
    return offline;
  }
}
