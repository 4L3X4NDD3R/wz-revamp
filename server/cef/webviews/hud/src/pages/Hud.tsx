import { useHud } from "../hudStore";
import Altimeter from "./Altimeter";
import HudA from "./HudA";
import HudB from "./HudB";
import HudC from "./HudC";
import KeyPanel from "./KeyPanel";
import ReloadBanner from "./ReloadBanner";
import { HudScale } from "./parts";

/** The WZ HUD: draws the variant the server chose for this player. */
export default function Hud() {
  const s = useHud();
  if (!s.enabled) return null;
  return (
    <HudScale>
      {s.variant === 1 ? <HudA s={s} /> : s.variant === 2 ? <HudB s={s} /> : <HudC s={s} />}
      <Altimeter s={s} />
      <ReloadBanner s={s} />
      <KeyPanel s={s} />
    </HudScale>
  );
}
