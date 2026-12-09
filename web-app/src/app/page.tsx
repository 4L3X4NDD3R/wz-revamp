import { Landing } from "@/components/landing/Landing";
import { getTops } from "@/lib/tops";

export const dynamic = "force-dynamic";

export default async function Home() {
  let initialTops;
  try {
    initialTops = await getTops();
  } catch {
    initialTops = undefined;
  }

  return <Landing initialTops={initialTops} />;
}
