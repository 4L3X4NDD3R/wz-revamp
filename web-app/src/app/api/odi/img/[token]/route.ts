import { NextResponse } from "next/server";
import { readFile } from "node:fs/promises";
import path from "node:path";
import type { ResultSetHeader, RowDataPacket } from "mysql2";
import { getPool } from "@/lib/db";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const TOKEN_RE = /^[a-f0-9]{32}$/;
const FILE_RE = /^[A-Za-z0-9._-]{1,128}$/;

const MIME: Record<string, string> = {
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".gif": "image/gif",
  ".webp": "image/webp",
};

function imageDir(): string {
  return process.env.ODI_IMAGE_DIR ?? path.join(process.cwd(), "odi-images");
}

/**
 * One-use image grant issued by the gamemode (odi_image_grants).
 * The token is consumed atomically, so a leaked URL stops working after the first read.
 */
export async function GET(_request: Request, context: { params: Promise<{ token: string }> }) {
  const { token } = await context.params;
  if (!TOKEN_RE.test(token)) {
    return new NextResponse(null, { status: 404 });
  }

  try {
    const pool = getPool();
    const [update] = await pool.execute<ResultSetHeader>(
      "UPDATE odi_image_grants SET used = 1 WHERE token = ? AND used = 0 AND expires_at > NOW()",
      [token]
    );
    if (update.affectedRows !== 1) {
      return new NextResponse(null, { status: 404 });
    }

    const [rows] = await pool.execute<RowDataPacket[]>(
      "SELECT image FROM odi_image_grants WHERE token = ? LIMIT 1",
      [token]
    );
    const image = path.basename(String(rows[0]?.image ?? ""));
    const mime = MIME[path.extname(image).toLowerCase()];
    if (!FILE_RE.test(image) || !mime) {
      return new NextResponse(null, { status: 404 });
    }

    const data = await readFile(path.join(imageDir(), image));
    return new NextResponse(new Uint8Array(data), {
      status: 200,
      headers: {
        "Content-Type": mime,
        "Cache-Control": "private, max-age=600",
        "X-Content-Type-Options": "nosniff",
      },
    });
  } catch {
    return new NextResponse(null, { status: 404 });
  }
}
