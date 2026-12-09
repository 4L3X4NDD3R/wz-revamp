"""Move maps between the WZ map library and the MapTogether editor.

  # library -> payload for the MapTogether `place` tool (objects array, max 2000 per call)
  python -I server/scripts/maps/maptogether.py to-place sf/barco.json [--at X Y Z] [--rz A] [--out FILE]

  # MapTogether `list_objects` result (saved as JSON) -> library JSON (then library_to_pawn.py)
  python -I server/scripts/maps/maptogether.py from-list objects.json --name "Mi base" --out server/maps/library/tr/mi-base.json

Checked against the editor (nov 2026): `place` takes
materials as [{"index", "type": "texture", "model", "txd", "texture", "color"}]
(ARGB unsigned) and `list_objects` returns them as {"<index>": {...}}. Text
materials use {"type": "text", ...} (see set_material) and haven't been tried.

The editor refuses the whole batch if one model is not in the mapper's game
files: today that is every object SA-MP added (ids 18631-19999), so to-place
leaves them out unless --all, and reports how many (they stay in the library).
"""
import argparse
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from tstudio_import import summary, write_map  # noqa: E402

LIB = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "maps", "library")
SAMP_FIRST = 18631


def load(path):
    if not os.path.exists(path):
        path = os.path.join(LIB, path)
    return json.load(open(path, encoding="utf-8"))


def mover(d, at, rz):
    if d["kind"] == "prefab":
        origin = [0.0, 0.0, -d.get("z_offset", 0.0)]
        target = at or [0.0, 0.0, 0.0]
    else:
        origin = d["center"]
        target = at
    ca, sa = math.cos(math.radians(rz)), math.sin(math.radians(rz))

    def move(p):
        if target is None:
            return list(p)
        x, y, z = p[0] - origin[0], p[1] - origin[1], p[2] - origin[2]
        return [target[0] + x * ca - y * sa, target[1] + x * sa + y * ca, target[2] + z]
    return move


def to_place(a):
    d = load(a.map)
    move = mover(d, a.at, a.rz)
    items, skipped = [], 0
    for o in d["objects"]:
        if o["model"] >= SAMP_FIRST and not a.all:
            skipped += 1
            continue
        x, y, z = move(o["pos"])
        it = {"model": o["model"], "x": round(x, 4), "y": round(y, 4), "z": round(z, 4),
              "rx": o["rot"][0], "ry": o["rot"][1], "rz": round(o["rot"][2] + a.rz, 4)}
        mats = [{"index": m["slot"], "type": "texture", "model": m["model"], "txd": m["txd"],
                 "texture": m["texture"], "color": m["color"]} for m in o.get("materials", [])]
        if mats:
            it["materials"] = mats
        items.append(it)
    text = json.dumps(items, separators=(",", ":"))
    if a.out:
        open(a.out, "w", encoding="utf-8").write(text)
    else:
        print(text)
    print(f"{d['name']}: {len(items)} objects for place, {skipped} SA-MP objects left out"
          f"{' (texts not included)' if any(o.get('texts') for o in d['objects']) else ''}", file=sys.stderr)


def from_list(a):
    raw = json.load(open(a.list, encoding="utf-8"))
    objs = raw["objects"] if isinstance(raw, dict) else raw
    out = []
    for o in objs:
        e = {"model": o["model"], "pos": [o["x"], o["y"], o["z"]], "rot": [o.get("rx", 0), o.get("ry", 0), o.get("rz", 0)]}
        mats = o.get("materials") or {}
        if isinstance(mats, dict):
            mats = [dict(v, index=int(k)) for k, v in mats.items()]
        tex = [{"slot": m["index"], "model": m.get("model", -1), "txd": m["txd"], "texture": m["texture"],
                "color": m.get("color", 0)} for m in mats if m.get("type") == "texture"]
        if tex:
            e["materials"] = sorted(tex, key=lambda m: m["slot"])
        if o.get("group") is not None:
            e["group"] = o["group"]
        out.append(e)
    head = {"name": a.name, "kind": "map", "source": "maptogether", **summary(out),
            "objects_count": len(out), "removed_count": 0, "unresolved_materials": 0}
    write_map(a.out, head, out, [])
    print(f"{a.out}: {len(out)} objects (removed buildings: add them by hand or from the editor's export)")


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("to-place")
    p.add_argument("map")
    p.add_argument("--at", nargs=3, type=float)
    p.add_argument("--rz", type=float, default=0.0)
    p.add_argument("--all", action="store_true", help="keep SA-MP models (the editor refuses them today)")
    p.add_argument("--out")
    p = sub.add_parser("from-list")
    p.add_argument("list")
    p.add_argument("--name", required=True)
    p.add_argument("--out", required=True)
    a = ap.parse_args()
    {"to-place": to_place, "from-list": from_list}[a.cmd](a)


if __name__ == "__main__":
    main()
