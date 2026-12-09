import { NextResponse } from "next/server";
import { getPlayerProfile } from "@/lib/player-stats";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

type RouteContext = {
  params: Promise<{ name: string }>;
};

export async function GET(_request: Request, context: RouteContext) {
  const { name: rawName } = await context.params;
  const name = decodeURIComponent(rawName ?? "").trim();
  if (!name || name.length > 24) {
    return NextResponse.json({ error: "not found" }, { status: 404 });
  }

  try {
    const profile = await getPlayerProfile(name);
    if (!profile) {
      return NextResponse.json({ error: "not found" }, { status: 404 });
    }
    return NextResponse.json(profile, {
      headers: {
        "Cache-Control": "public, s-maxage=30, stale-while-revalidate=60",
      },
    });
  } catch (err) {
    console.error("player query failed", err);
    return NextResponse.json({ error: "database unavailable" }, { status: 503 });
  }
}
