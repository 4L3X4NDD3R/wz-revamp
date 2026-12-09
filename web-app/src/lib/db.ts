import mysql, { type Pool } from "mysql2/promise";

let pool: Pool | null = null;

export function getPool(): Pool {
  if (!pool) {
    pool = mysql.createPool({
      host: process.env.MYSQL_HOST ?? "127.0.0.1",
      port: Number(process.env.MYSQL_PORT ?? 3306),
      user: process.env.MYSQL_USER ?? "root",
      password: process.env.MYSQL_PASSWORD ?? "admin",
      database: process.env.MYSQL_DATABASE ?? "wz_db",
      connectionLimit: 4,
      waitForConnections: true,
    });
  }
  return pool;
}

/** @deprecated Prefer getPool() for request handlers */
export function createPool() {
  return getPool();
}

export async function pingDatabase(): Promise<boolean> {
  try {
    await getPool().query("SELECT 1");
    return true;
  } catch {
    return false;
  }
}
