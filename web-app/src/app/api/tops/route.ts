import { NextResponse } from "next/server";
import { getTops } from "@/lib/tops";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export async function GET() {
  try {
    const tops = await getTops();
    return NextResponse.json(tops, {
      headers: {
        "Cache-Control": "public, s-maxage=30, stale-while-revalidate=60",
      },
    });
  } catch (err) {
    console.error("tops query failed", err);
    return NextResponse.json({ error: "database unavailable" }, { status: 503 });
  }
}
