import { getPlayerProfile } from "@/lib/player-stats";
import { renderPlayerOgCard } from "@/lib/og-card";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

type RouteContext = {
  params: Promise<{ name: string }>;
};

export async function GET(_request: Request, context: RouteContext) {
  const { name: rawName } = await context.params;
  const name = decodeURIComponent(rawName ?? "").trim();
  if (!name || name.length > 24) {
    return new Response("not found", { status: 404 });
  }

  let profile;
  try {
    profile = await getPlayerProfile(name);
  } catch (err) {
    console.error("og player query failed", err);
    return new Response("database unavailable", { status: 503 });
  }

  if (!profile) {
    return new Response("not found", { status: 404 });
  }

  try {
    const png = await renderPlayerOgCard(profile);
    return new Response(new Uint8Array(png), {
      headers: {
        "Content-Type": "image/png",
        "Cache-Control": "public, s-maxage=60, stale-while-revalidate=120",
      },
    });
  } catch (err) {
    console.error("og render failed", err);
    return new Response("og render failed", { status: 500 });
  }
}
