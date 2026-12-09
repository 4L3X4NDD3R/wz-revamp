"""Import Texture Studio maps into the WZ map library (server/maps/library).

    python -I server/scripts/maps/tstudio_import.py "<Texture Studio folder>" server/maps

Reads scriptfiles/tstudio/SavedMaps/*.db (newest version of every map) and
PreFabs/*.db. Texture Studio stores materials as indexes into its own texture
and font tables, which are compiled into tstudio.amx; the exported .txt files
(ExportMaps, ImportMaps) have them resolved, so the lookup tables are rebuilt by
matching the objects of every .db against the exported copies of the same map.
Anything that cannot be resolved is counted in "unresolved" and left out.

It also imports a Pawn file with CreateDynamicObject / SetDynamicObjectMaterial
lines (the old filterscripts/maps.pwn) with --pawn NAME=PATH.

Output: one JSON per map, one object per line, plus index.json.
"""
import argparse
import collections
import datetime
import json
import os
import re
import sqlite3
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wz_counties import county_tally  # noqa: E402

# ---------------------------------------------------------------- decoding


def decode_array(blob):
    """Texture Studio packs int arrays 6 bits per byte: lead bytes are 01xxxxxx,
    the last byte of a value is 1?xxxxxx. The first four values are a header
    (byte length). Trailing NUL bytes are padding."""
    if blob is None:
        return []
    if isinstance(blob, str):
        blob = blob.encode("latin-1")
    out, acc = [], 0
    for b in blob:
        if b == 0:
            continue
        acc = (acc << 6) | (b & 0x3F)
        if b & 0x80:
            out.append(acc)
            acc = 0
    return out[4:]


def u32(v):
    return v & 0xFFFFFFFF


def amx_data(path):
    """Data section of a (compact) AMX file, as unsigned cells."""
    import array
    import struct
    d = open(path, "rb").read()
    _size, magic, _fv, _av, flags, _ds, cod, dat, _hea, _stp, _cip = struct.unpack("<iHBBHHiiiii", d[:32])
    if magic != 0xF1E0:
        raise ValueError("not an AMX file")
    if not flags & 0x04:  # not compact: cells as they are
        a = array.array("I")
        a.frombytes(d[dat:dat + (len(d) - dat) // 4 * 4])
        return a
    cells = array.array("I")
    c = 0
    neg = None
    for b in d[cod:]:
        if neg is None:
            neg = b & 0x40
        c = (c << 7) | (b & 0x7F)
        if not b & 0x80:
            if neg:
                c -= 1 << (7 * ((c.bit_length() + 6) // 7) if c else 0)
            cells.append(c & 0xFFFFFFFF)
            c = 0
            neg = None
    return cells[(dat - cod) // 4:]


def _cstr(cells, off, n):
    s = []
    for x in cells[off:off + n]:
        if x == 0:
            break
        s.append(chr(x & 0xFF))
    return "".join(s)


def texture_table(cells):
    """Texture Studio's ObjectTextures[]: {model, txd[32], texture[32]}; entry 0
    is {0, "INVALID", "INVALID"}."""
    pat = [ord(ch) for ch in "INVALID"] + [0]
    for i in range(1, len(cells) - 80):
        if cells[i] == pat[0] and list(cells[i:i + 8]) == pat and cells[i - 1] == 0 \
                and list(cells[i + 32:i + 40]) == pat:
            start = i - 1
            break
    else:
        raise ValueError("texture table not found in tstudio.amx")
    table = []
    k = start
    while True:
        model = cells[k]
        model = model - (1 << 32) if model & 0x80000000 else model
        txd, tex = _cstr(cells, k + 1, 32), _cstr(cells, k + 33, 32)
        if not txd or not -2000 <= model <= 20000 or any(not 32 <= ord(ch) < 127 for ch in txd + tex):
            break
        table.append((model, txd, tex))
        k += 65
    return table


# ---------------------------------------------------------------- pawn parsing

NUM = r"(-?\d+(?:\.\d+)?)"
RE_CREATE = re.compile(r"(?:(tmpobjid)\s*=\s*)?Create(?:Dynamic)?Object\s*\(\s*" + r"\s*,\s*".join([NUM] * 7) + r"([^;]*)\)\s*;")
RE_MAT = re.compile(r"Set(?:Dynamic)?ObjectMaterial\s*\(\s*tmpobjid\s*,\s*(\d+)\s*,\s*(-?\d+)\s*,\s*\"([^\"]*)\"\s*,\s*\"([^\"]*)\"\s*,\s*(0x[0-9A-Fa-f]+|-?\d+)\s*\)")
RE_TEXT = re.compile(r"Set(?:Dynamic)?ObjectMaterialText\s*\(\s*tmpobjid\s*,\s*(\d+)\s*,\s*\"((?:[^\"\\]|\\.)*)\"\s*,\s*(\d+)\s*,\s*\"([^\"]*)\"\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(0x[0-9A-Fa-f]+|-?\d+)\s*,\s*(0x[0-9A-Fa-f]+|-?\d+)\s*,\s*(\d+)\s*\)")
RE_RB = re.compile(r"RemoveBuildingForPlayer\s*\(\s*\w+\s*,\s*" + r"\s*,\s*".join([NUM] * 5))
# "// BASE BAF" style headings (not commented-out code, not //// rulers).
RE_SECTION = re.compile(r"^\s*//\s*([^(/=;]+?)\s*$")


def num(s):
    return int(s, 16) if s.lower().startswith("0x") else int(s)


def parse_pawn(path):
    """Objects (with their materials) and removed buildings of a Pawn map."""
    objs, rbs = [], []
    cur = None
    section = ""
    with open(path, "r", encoding="latin-1") as f:
        for raw in f:
            line = raw.strip()
            m = RE_SECTION.match(line)
            if m:
                section = m.group(1)
                continue
            code = line.split("//")[0] if "\"" not in line else line
            m = RE_CREATE.search(code)
            if m:
                g = m.groups()
                extra = [p.strip() for p in g[8].split(",") if p.strip()]
                dd = None
                if len(extra) >= 5:
                    try:
                        dd = float(extra[4])
                    except ValueError:
                        pass
                cur = {
                    "model": int(g[1]),
                    "pos": [float(g[2]), float(g[3]), float(g[4])],
                    "rot": [float(g[5]), float(g[6]), float(g[7])],
                }
                if dd:
                    cur["dd"] = dd
                if section:
                    cur["section"] = section
                objs.append(cur)
                if not g[0]:
                    cur = None
                continue
            m = RE_MAT.search(code)
            if m and cur is not None:
                slot, model, txd, tex, color = m.groups()
                cur.setdefault("materials", []).append({
                    "slot": int(slot), "model": int(model), "txd": txd, "texture": tex, "color": u32(num(color))})
                continue
            m = RE_TEXT.search(line)
            if m and cur is not None:
                slot, text, size, font, fsize, bold, fcol, bcol, align = m.groups()
                cur.setdefault("texts", []).append({
                    "slot": int(slot), "text": text, "size": int(size), "font": font, "font_size": int(fsize),
                    "bold": int(bold), "font_color": u32(num(fcol)), "back_color": u32(num(bcol)), "align": int(align)})
                continue
            m = RE_RB.search(code)
            if m:
                g = m.groups()
                rb = {"model": int(float(g[0])), "pos": [float(g[1]), float(g[2]), float(g[3])], "radius": float(g[4])}
                if section:
                    rb["section"] = section
                rbs.append(rb)
    return objs, rbs


# ---------------------------------------------------------------- lookups


def okey(model, x, y, z):
    return (int(model), round(x, 1), round(y, 1), round(z, 1))


def db_rows(path):
    c = sqlite3.connect("file:" + path + "?mode=ro", uri=True)
    c.row_factory = sqlite3.Row
    # SA-MP text is Windows-1252; latin-1 keeps every byte (decode_array needs them).
    c.text_factory = lambda b: b.decode("latin-1")
    return c, list(c.execute("SELECT * FROM Objects"))


def build_lookups(ts_dir, table):
    """Texture indexes come straight from tstudio.amx; the exported .txt copies
    are only used to check them and to learn the font indexes."""
    exported = {}
    for sub in ("ExportMaps", "ImportMaps"):
        d = os.path.join(ts_dir, sub)
        for fn in os.listdir(d):
            if fn.endswith(".txt"):
                for o in parse_pawn(os.path.join(d, fn))[0]:
                    if o.get("materials") or o.get("texts"):
                        exported[okey(o["model"], *o["pos"])] = o

    check = collections.Counter()
    font = collections.defaultdict(collections.Counter)
    colors = collections.Counter()
    for sub in ("SavedMaps", "PreFabs"):
        d = os.path.join(ts_dir, sub)
        for fn in os.listdir(d):
            if not fn.endswith(".db"):
                continue
            _c, rows = db_rows(os.path.join(d, fn))
            for r in rows:
                e = exported.get(okey(r["ModelID"], r["xPos"], r["yPos"], r["zPos"]))
                if not e:
                    continue
                idx = decode_array(r["TextureIndex"])
                col = decode_array(r["ColorIndex"])
                for mat in e.get("materials", []):
                    s = mat["slot"]
                    if s < len(idx) and idx[s]:
                        got = table[idx[s]] if idx[s] < len(table) else None
                        check[got is not None and got[1:] == (mat["txd"], mat["texture"])] += 1
                    if s < len(col):
                        colors[u32(col[s]) == mat["color"]] += 1
                if r["usetext"] and e.get("texts"):
                    t = e["texts"][0]
                    font[r["FontFace"]][t["font"]] += 1
    tex_map = {i: t for i, t in enumerate(table) if i}
    font_map = {k: v.most_common(1)[0][0] for k, v in font.items()}
    return tex_map, font_map, colors, check


# ---------------------------------------------------------------- db import


def import_db(path, tex_map, font_map, stats):
    c, rows = db_rows(path)
    objs = []
    for r in rows:
        o = {
            "model": r["ModelID"],
            "pos": [round(r["xPos"], 5), round(r["yPos"], 5), round(r["zPos"], 5)],
            "rot": [round(r["rxRot"], 5), round(r["ryRot"], 5), round(r["rzRot"], 5)],
        }
        keys = r.keys()
        if "DrawDistance" in keys and r["DrawDistance"] and r["DrawDistance"] != 300.0:
            o["dd"] = r["DrawDistance"]
        if "GroupID" in keys and r["GroupID"] not in (None, 0):
            o["group"] = r["GroupID"]
        if "Note" in keys and r["Note"]:
            o["note"] = r["Note"]
        idx = decode_array(r["TextureIndex"])
        col = decode_array(r["ColorIndex"])
        mats = []
        for s in range(max(len(idx), len(col))):
            t = idx[s] if s < len(idx) else 0
            cl = u32(col[s]) if s < len(col) else 0
            if not t and not cl:
                continue
            if t:
                if t not in tex_map:
                    stats["unresolved"] += 1
                    continue
                m, txd, name = tex_map[t]
            else:
                m, txd, name = -1, "none", "none"
            mats.append({"slot": s, "model": m, "txd": txd, "texture": name, "color": cl})
            stats["materials"] += 1
        if mats:
            o["materials"] = mats
        if r["usetext"]:
            fname = font_map.get(r["FontFace"])
            if fname is None:
                stats["unresolved_fonts"] += 1
                fname = "Arial"
            slot = r["usetext"] - 1  # usetext is the material slot + 1
            if "materials" in o:
                o["materials"] = [m for m in o["materials"] if m["slot"] != slot] or None
                if o["materials"] is None:
                    del o["materials"]
            o["texts"] = [{
                "slot": slot, "text": r["ObjectText"], "size": (r["FontSize"] + 1) * 10, "font": fname,
                "font_size": r["TextFontSize"], "bold": r["FontBold"], "font_color": u32(r["FontColor"]),
                "back_color": u32(r["BackColor"]), "align": r["Alignment"]}]
        objs.append(o)

    tables = {n for (n,) in c.execute("SELECT name FROM sqlite_master WHERE type='table'")}
    rbs = []
    if "RemovedBuildings" in tables:
        rbs = [{"model": m, "pos": [x, y, z], "radius": rad}
               for (m, x, y, z, rad) in c.execute("SELECT ModelID, xPos, yPos, zPos, Range FROM RemovedBuildings")]
    meta = {}
    if "Settings" in tables:
        s = c.execute("SELECT * FROM Settings").fetchone()
        if s:
            meta["edited"] = datetime.datetime.fromtimestamp(s["LastTime"]).strftime("%Y-%m-%d") if s["LastTime"] else ""
            meta["author"] = s["Author"]
            if s["Interior"] not in (None, -1):
                meta["interior"] = s["Interior"]
            if s["VirtualWorld"] not in (None, -1):
                meta["world"] = s["VirtualWorld"]
    if "PrefabInfo" in tables:
        z = c.execute("SELECT zOFF FROM PrefabInfo").fetchone()
        meta["z_offset"] = z[0] if z else 0.0
    return objs, rbs, meta


# ---------------------------------------------------------------- output


def summary(objs):
    if not objs:
        return {}
    xs = [o["pos"][0] for o in objs]
    ys = [o["pos"][1] for o in objs]
    zs = [o["pos"][2] for o in objs]
    tally = county_tally((o["pos"][0], o["pos"][1], o["pos"][2]) for o in objs)
    main = max(tally.items(), key=lambda kv: kv[1])[0]
    top = collections.Counter(o["model"] for o in objs).most_common(8)
    return {
        "county": main,
        "counties": dict(sorted(tally.items(), key=lambda kv: -kv[1])),
        "center": [round(sum(xs) / len(xs), 1), round(sum(ys) / len(ys), 1), round(sum(zs) / len(zs), 1)],
        "bbox": [round(min(xs), 1), round(min(ys), 1), round(min(zs), 1), round(max(xs), 1), round(max(ys), 1), round(max(zs), 1)],
        "top_models": [[m, n] for m, n in top],
    }


def write_map(path, head, objs, rbs):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("{\n")
        for k, v in head.items():
            f.write(f"  {json.dumps(k)}: {json.dumps(v, ensure_ascii=False)},\n")
        f.write('  "removed_buildings": [')
        f.write(",".join("\n    " + json.dumps(r) for r in rbs))
        f.write("\n  ],\n" if rbs else "],\n")
        f.write('  "objects": [')
        f.write(",".join("\n    " + json.dumps(o, ensure_ascii=False) for o in objs))
        f.write("\n  ]\n}\n" if objs else "]\n}\n")


# Maps outside every county are not used in game (kept as reference only).
FOLDERS = {"OUT": "archived", "INT": "interiors"}


def slug(name):
    s = re.sub(r"[^A-Za-z0-9]+", "-", name).strip("-").lower()
    return s or "map"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("tstudio_root")
    ap.add_argument("out")
    ap.add_argument("--pawn", action="append", default=[], help="NAME=PATH of a Pawn map to import too")
    a = ap.parse_args()

    ts = os.path.join(a.tstudio_root, "scriptfiles", "tstudio")
    table = texture_table(amx_data(os.path.join(a.tstudio_root, "filterscripts", "tstudio.amx")))
    tex_map, font_map, color_check, tex_check = build_lookups(ts, table)
    print(f"texture table: {len(table)} entries; matching exports: textures {tex_check[True]}/{sum(tex_check.values())}, "
          f"colors {color_check[True]}/{sum(color_check.values())}; fonts known: {len(font_map)}")

    index = []
    used = set()
    lib =os.path.join(a.out, "library")
    for sub, kind in (("SavedMaps", "map"), ("PreFabs", "prefab")):
        d = os.path.join(ts, sub)
        for fn in sorted(os.listdir(d)):
            if not fn.endswith(".db"):
                continue
            stats = collections.Counter()
            objs, rbs, meta = import_db(os.path.join(d, fn), tex_map, font_map, stats)
            if not objs:
                print(f"skip empty {sub}/{fn}")
                continue
            name = fn[:-3]
            info = summary(objs) if kind == "map" else {}
            folder = "prefabs" if kind == "prefab" else FOLDERS.get(info["county"], info["county"].lower())
            rel = f"{folder}/{slug(name)}.json"
            n = 2
            while rel in used:
                rel = f"{folder}/{slug(name)}-{n}.json"
                n += 1
            used.add(rel)
            head = {"name": name, "kind": kind, "source": f"tstudio/{sub}/{fn}", **meta, **info,
                    "objects_count": len(objs), "removed_count": len(rbs),
                    "unresolved_materials": stats["unresolved"]}
            write_map(os.path.join(lib, rel), head, objs, rbs)
            index.append({k: head[k] for k in head if k not in ("top_models", "counties", "bbox")} | {"file": rel})
            print(f"{rel:48} {len(objs):5} obj {len(rbs):4} rb  mats {stats['materials']:5}  unresolved {stats['unresolved']}")

    for spec in a.pawn:
        name, path = spec.split("=", 1)
        objs, rbs = parse_pawn(path)
        info = summary(objs)
        rel = f"live/{slug(name)}.json"
        head = {"name": name, "kind": "live", "source": os.path.basename(path), **info,
                "objects_count": len(objs), "removed_count": len(rbs), "unresolved_materials": 0}
        write_map(os.path.join(lib, rel), head, objs, rbs)
        index.append({k: head[k] for k in head if k not in ("top_models", "counties", "bbox")} | {"file": rel})
        print(f"{rel:48} {len(objs):5} obj {len(rbs):4} rb")

    with open(os.path.join(a.out, "library", "index.json"), "w", encoding="utf-8", newline="\n") as f:
        f.write("[\n" + ",\n".join("  " + json.dumps(e, ensure_ascii=False) for e in index) + "\n]\n")


if __name__ == "__main__":
    main()
