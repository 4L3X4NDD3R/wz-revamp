import type { RowDataPacket } from "mysql2";
import { getPool } from "./db";
import { getWeaponName } from "./weapons";

export interface WeaponStat {
  weapon: number;
  name: string;
  kills: number;
}

export interface PlayerProfile {
  id: number;
  name: string;
  kills: number;
  deaths: number;
  captures: number;
  score: number;
  money: number;
  playtime: number;
  equippedBanner: string;
  clanName: string | null;
  weapons: WeaponStat[];
}

interface UserRow extends RowDataPacket {
  id: number;
  name: string;
  kills: number;
  deaths: number;
  captures: number;
  score: number;
  money: number;
  playtime: number;
  equipped_banner: string;
  clan_name: string | null;
}

interface WeaponRow extends RowDataPacket {
  weapon: number;
  cnt: number;
}

export async function getPlayerProfile(name: string): Promise<PlayerProfile | null> {
  const pool = getPool();
  const [users] = await pool.query<UserRow[]>(
    `SELECT u.id, u.name, u.kills, u.deaths, u.captures, u.score, u.money, u.playtime,
            u.equipped_banner, c.name AS clan_name
     FROM users u
     LEFT JOIN clans c ON c.id = u.clan_id
     WHERE LOWER(u.name) = LOWER(?)
     LIMIT 1`,
    [name]
  );

  const user = users[0];
  if (!user) return null;

  const [weaponRows] = await pool.query<WeaponRow[]>(
    `SELECT weapon, COUNT(*) AS cnt
     FROM kills
     WHERE killer_id = ?
     GROUP BY weapon
     ORDER BY cnt DESC
     LIMIT 8`,
    [user.id]
  );

  return {
    id: Number(user.id),
    name: user.name,
    kills: Number(user.kills) || 0,
    deaths: Number(user.deaths) || 0,
    captures: Number(user.captures) || 0,
    score: Number(user.score) || 0,
    money: Number(user.money) || 0,
    playtime: Number(user.playtime) || 0,
    equippedBanner: user.equipped_banner || "warzone",
    clanName: user.clan_name,
    weapons: weaponRows.map((row) => ({
      weapon: Number(row.weapon),
      name: getWeaponName(Number(row.weapon)),
      kills: Number(row.cnt) || 0,
    })),
  };
}
