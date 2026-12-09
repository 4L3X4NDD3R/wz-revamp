"""Turn a map from server/maps/library into Pawn for a county file of the maps module.

    python -I server/scripts/maps/library_to_pawn.py server/maps/library/tr/nueva-faa.json
    python -I server/scripts/maps/library_to_pawn.py prefabs/torre-militar-01.json --at 120.5 1900 18 --rz 90

Prints two blocks: the objects (paste inside Maps_XX_Load) and the removed
buildings (paste inside Maps_XX_RemoveBuildings). --at moves the map so its
origin (prefabs) or its center (maps) lands on that point; --rz turns it around
that point (a world Z turn adds to rz because SA-MP rotates Z last: Rz*Rx*Ry).
Object text comes out as stored (Windows-1252 accents): the map files are
ASCII, so check accented text before pasting (see CLAUDE.md, encoding).
"""
import argparse
import json
import math
import os
import sys


def fmt(v):
    return f"{v:.6f}"


def pawn_str(s):
    return s.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("map")
    ap.add_argument("--at", nargs=3, type=float, metavar=("X", "Y", "Z"))
    ap.add_argument("--rz", type=float, default=0.0, help="extra rotation around Z, degrees")
    ap.add_argument("--stream", type=float, default=300.0, help="default stream/draw distance")
    ap.add_argument("--section", help="only objects of this section (live maps, e.g. \"BASE CML\")")
    a = ap.parse_args()

    path = a.map
    if not os.path.exists(path):
        path = os.path.join(os.path.dirname(__file__), "..", "..", "maps", "library", a.map)
    d = json.load(open(path, encoding="utf-8"))
    if a.section:
        d["objects"] = [o for o in d["objects"] if o.get("section") == a.section]
        d["removed_buildings"] = [r for r in d["removed_buildings"] if r.get("section") == a.section]
        d["name"] += f" / {a.section}"

    if d["kind"] == "prefab":
        origin = [0.0, 0.0, -d.get("z_offset", 0.0)]
    else:
        origin = d["center"]
    target = a.at if a.at else (None if d["kind"] != "prefab" else [0.0, 0.0, 0.0])
    ang = math.radians(a.rz)
    ca, sa = math.cos(ang), math.sin(ang)

    def place(p):
        if target is None:
            return p
        x, y, z = p[0] - origin[0], p[1] - origin[1], p[2] - origin[2]
        return [target[0] + x * ca - y * sa, target[1] + x * sa + y * ca, target[2] + z]

    out = sys.stdout
    out.write(f"    // {d['name']} ({d['source']}, {len(d['objects'])} objects)\n")
    if any(o.get("materials") or o.get("texts") for o in d["objects"]):
        out.write("    new tmpobjid;\n")
    for o in d["objects"]:
        x, y, z = place(o["pos"])
        rx, ry, rz = o["rot"]
        rz = rz + a.rz
        call = f"CreateDynamicObject({o['model']}, {fmt(x)}, {fmt(y)}, {fmt(z)}, {fmt(rx)}, {fmt(ry)}, {fmt(rz)}"
        # Texture Studio maps carry their distances (300 when not stored);
        # Pawn maps without them used the streamer defaults.
        if "dd" in o or d["kind"] != "live":
            dd = o.get("dd", a.stream)
            call += f", -1, -1, -1, {dd:.2f}, {dd:.2f}"
        call += ")"
        if o.get("materials") or o.get("texts"):
            out.write(f"    tmpobjid = {call};\n")
            for m in o.get("materials", []):
                out.write(f"    SetDynamicObjectMaterial(tmpobjid, {m['slot']}, {m['model']}, \"{m['txd']}\", "
                          f"\"{m['texture']}\", 0x{m['color']:08X});\n")
            for t in o.get("texts", []):
                out.write(f"    SetDynamicObjectMaterialText(tmpobjid, {t['slot']}, \"{pawn_str(t['text'])}\", {t['size']}, "
                          f"\"{t['font']}\", {t['font_size']}, {t['bold']}, 0x{t['font_color']:08X}, "
                          f"0x{t['back_color']:08X}, {t['align']});\n")
        else:
            out.write(f"    {call};\n")

    if d["removed_buildings"]:
        out.write("\n    // RemoveBuildings (Maps_XX_RemoveBuildings)\n")
        for r in d["removed_buildings"]:
            x, y, z = r["pos"]
            out.write(f"    RemoveBuildingForPlayer(playerid, {r['model']}, {x:.4f}, {y:.4f}, {z:.4f}, {r['radius']:.2f});\n")


if __name__ == "__main__":
    main()
