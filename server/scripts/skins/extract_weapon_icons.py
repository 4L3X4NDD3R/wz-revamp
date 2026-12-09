"""Extract GTA SA's weapon HUD icons (the "<weapon>icon" textures of each weapon TXD in
gta3.img, plus "fist" from hud.txd) as PNGs named by weapon id, for the CEF HUD.

    python -I extract_weapon_icons.py <GTA folder> <out dir>

Writes <out>/<weaponid>.png (RGBA, as stored: GTA draws them white on transparent) and
<out>/index.json with the name each icon came from.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent / "vehicles"))
import rwskin as rw  # noqa: E402
import vehicle_files as vf  # noqa: E402

# weapon id -> TXD that carries its icon (names as in gta3.img)
WEAPON_TXD = {
    1: "brassknuckle", 2: "golfclub", 3: "nitestick", 4: "knifecur", 5: "bat", 6: "shovel", 7: "poolcue",
    8: "katana", 9: "chnsaw", 10: "gun_dildo1", 11: "gun_dildo2", 12: "gun_vibe1", 13: "gun_vibe2",
    14: "flowera", 15: "gun_cane", 16: "grenade", 17: "teargas", 18: "molotov", 22: "colt45", 23: "silenced",
    24: "desert_eagle", 25: "chromegun", 26: "sawnoff", 27: "shotgspa", 28: "micro_uzi", 29: "mp5lng",
    30: "ak47", 31: "m4", 32: "tec9", 33: "cuntgun", 34: "sniper", 35: "rocketla", 36: "heatseek",
    37: "flame", 38: "minigun", 39: "satchel", 41: "spraycan", 42: "fire_ex", 43: "camera",
    44: "nvgoggles", 45: "irgoggles", 46: "gun_para",
}


def main():
    gta, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    files = vf.read_img(gta / "models" / "gta3.img")
    index = {}
    for wid, name in WEAPON_TXD.items():
        blob = files.get(f"{name}.txd")
        if blob is None:
            print(f"{wid}: {name}.txd not in gta3.img")
            continue
        n = 12 + int.from_bytes(blob[4:8], "little")
        try:
            textures = rw.read_txd(blob[:n])
        except Exception as e:  # unsupported raster: skip
            print(f"{wid}: {name}: {e}")
            continue
        icons = [t for t in textures if "icon" in t.name.lower()]
        if not icons:
            print(f"{wid}: {name}: no icon texture ({[t.name for t in textures]})")
            continue
        t = icons[0]
        Image.fromarray(np.ascontiguousarray(t.rgba), "RGBA").save(out / f"{wid}.png")
        index[wid] = f"{name}:{t.name} {t.rgba.shape[1]}x{t.rgba.shape[0]}"
    hud = rw.read_txd((gta / "models" / "hud.txd").read_bytes())
    for t in hud:
        if t.name.lower() == "fist":
            Image.fromarray(np.ascontiguousarray(t.rgba), "RGBA").save(out / "0.png")
            index[0] = "hud:fist"
    (out / "index.json").write_text(json.dumps(index, indent=1))
    print(f"{len(index)} icons -> {out}")


if __name__ == "__main__":
    main()
