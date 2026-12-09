"""Render textured previews of GTA SA vehicle models (DFF + TXD) to identify them.

    python -I render_vehicle.py <folder with name.dff/name.txd pairs> <out dir> [--only a b ...]

Writes <out>/<name>/{ThreeQuarter,Side,Top}.png and <out>/sheet_<n>.png (contact sheets).
Needs Blender (same path as optimize_skins.py). Originals are only read.
Parts drawn: every renderable atomic except damage / low-detail variants ("_dam", "_vlo").
Textures the mod does not carry (vehicle.txd shared ones) draw flat grey; GTA's paint
placeholder colours draw olive (primary) and light grey (secondary).
"""
import argparse
import json
import struct
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "skins"))
import rwskin as rw  # noqa: E402

BLENDER = Path.home() / "Tools/blender-4.2.23-windows-x64/blender.exe"
T_FRAMELIST, T_ATOMIC, T_FRAME = 0x0E, 0x14, 0x253F2FE


def frames_world(clump):
    fl = clump.find(T_FRAMELIST)
    p = fl.find(rw.T_STRUCT).payload
    count = struct.unpack_from("<I", p, 0)[0]
    names = []
    for ext in fl.find_all(rw.T_EXT):
        node = next((c for c in ext.children if c.type == T_FRAME), None)
        names.append(node.payload.decode("latin1").rstrip("\0") if node else "")
    local, parent = [], []
    for i in range(count):
        f = struct.unpack_from("<12fii", p, 4 + i * 56)
        m = np.eye(4)
        m[:3, :3] = np.array(f[:9]).reshape(3, 3)   # rows: right, up, at
        m[3, :3] = f[9:12]
        local.append(m)
        parent.append(f[12])
    world = [None] * count

    def get(i):
        if world[i] is None:
            world[i] = local[i] if parent[i] < 0 else local[i] @ get(parent[i])
        return world[i]

    return names, [get(i) for i in range(count)]


def read_geometry(g):
    p = g.find(rw.T_STRUCT).payload
    flags, nt, nv, nmorph = struct.unpack_from("<IIII", p, 0)
    off = 16
    if flags & 0x08:
        off += nv * 4
    num_uv = (flags >> 16) & 0xFF or (1 if flags & 0x04 else 0)
    uvs = np.zeros((nv, 2), np.float32)
    if num_uv:
        uvs = np.frombuffer(p, "<f4", nv * 2, off).reshape(nv, 2).copy()
        off += nv * 8 * num_uv
    raw = np.frombuffer(p, "<u2", nt * 4, off).reshape(nt, 4)
    off += nt * 8
    off += 16
    has_verts, has_normals = struct.unpack_from("<II", p, off)
    off += 8
    pos = np.frombuffer(p, "<f4", nv * 3, off).reshape(nv, 3).copy()
    faces = np.stack([raw[:, 1], raw[:, 0], raw[:, 3]], 1).astype(np.int64)
    face_mat = raw[:, 2].astype(np.int64)
    ext = g.find(rw.T_EXT)
    bm = ext.find(rw.T_BINMESH) if ext is not None else None
    if bm is not None:
        d = bm.payload
        bflags, n_mesh, _ = struct.unpack_from("<III", d, 0)
        if bflags == 0:
            o, fl, ml = 12, [], []
            for _ in range(n_mesh):
                cnt, mat = struct.unpack_from("<II", d, o)
                o += 8
                fl.append(np.frombuffer(d, "<u4", cnt, o).reshape(-1, 3).astype(np.int64))
                o += cnt * 4
                ml.append(np.full(cnt // 3, mat, np.int64))
            if fl:
                faces, face_mat = np.concatenate(fl), np.concatenate(ml)
    return pos, uvs, faces, face_mat


def material_info(g):
    """[(texture name or None, (r, g, b, a))] per material slot, resolving shared refs."""
    ml = g.find(rw.T_MATLIST)
    count = struct.unpack_from("<I", ml.find(rw.T_STRUCT).payload, 0)[0]
    refs = struct.unpack_from(f"<{count}i", ml.find(rw.T_STRUCT).payload, 4)
    mats = iter(ml.find_all(rw.T_MATERIAL))
    out = []
    for ref in refs:
        if ref >= 0:
            out.append(out[ref])
            continue
        m = next(mats)
        color = struct.unpack_from("<4B", m.find(rw.T_STRUCT).payload, 4)
        tex = m.find(rw.T_TEXTURE)
        name = rw._string(tex.find_all(rw.T_STRING)[0]) if tex else None
        out.append((name, color))
    return out


def dump(name, dff_path, txd_path, work):
    raw = dff_path.read_bytes()
    raw = raw[:12 + struct.unpack_from("<I", raw, 4)[0]]   # some mods pad after the clump
    tree = rw.load_tree(raw)
    names, world = frames_world(tree)
    geoms = tree.find(rw.T_GEOMLIST).find_all(rw.T_GEOMETRY)
    tex_png = {}
    try:
        for t in rw.read_txd(txd_path.read_bytes()):
            f = work / f"{name}_{t.name.lower()}.png"
            Image.fromarray(t.rgba, "RGBA").save(f)
            tex_png[t.name.lower()] = str(f)
    except Exception as e:  # unsupported texture format: draw grey
        print(f"  {name}: texture read failed ({e})")
    P, U, F, M = [], [], [], []
    mats, base = [], 0
    nverts = 0
    for at in tree.find_all(T_ATOMIC):
        fi, gi = struct.unpack_from("<II", at.find(rw.T_STRUCT).payload, 0)
        fname = names[fi].lower() if fi < len(names) else ""
        if fname.endswith("_dam") or fname.endswith("_vlo") or "lod" in fname:
            continue
        pos, uvs, faces, fmat = read_geometry(geoms[gi])
        if not np.isfinite(pos).all() or np.abs(pos).max() > 200:
            print(f"  {name}: skipped atomic on frame {names[fi]!r}: garbage vertices (max {np.abs(pos).max():.3g})")
            continue
        h = np.concatenate([pos, np.ones((len(pos), 1), np.float32)], 1) @ world[fi]
        P.append(h[:, :3].astype(np.float32))
        U.append(uvs)
        F.append(faces + nverts)
        M.append(fmat + base)
        nverts += len(pos)
        info = material_info(geoms[gi])
        mats.extend(info)
        base += len(info)
    P, U, F, M = np.concatenate(P), np.concatenate(U), np.concatenate(F), np.concatenate(M)
    ok = (F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])   # degenerate faces crash Blender
    F, M = F[ok], M[ok]
    np.savez(work / f"{name}.npz", positions=P, uvs=U, faces=F, face_mat=M)
    jobs_mats = []
    for tex, color in mats:
        key = (tex or "").lower()
        jobs_mats.append({"tex": tex_png.get(key, ""), "color": list(color), "name": key})
    return {"mesh": str(work / f"{name}.npz"), "mats": jobs_mats, "out": None, "name": name}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("out")
    ap.add_argument("--only", nargs="*")
    args = ap.parse_args()
    folder, out = Path(args.folder), Path(args.out)
    work = out / "_work"
    work.mkdir(parents=True, exist_ok=True)
    jobs = []
    for dff in sorted(folder.glob("*.dff")):
        name = dff.stem
        if args.only and name not in args.only:
            continue
        txd = dff.with_suffix(".txd")
        if not txd.exists():
            print(f"{name}: no txd, skipped")
            continue
        try:
            j = dump(name, dff, txd, work)
        except Exception as e:
            print(f"{name}: parse failed: {e!r}")
            continue
        j["out"] = str(out / name)
        jobs.append(j)
        print(f"{name}: dumped")
    done = []
    for j in jobs:   # one Blender run per vehicle: a crash only loses that one
        jf = work / f"{j['name']}.job.json"
        jf.write_text(json.dumps([j]))
        cmd = [str(BLENDER), "-b", "--factory-startup", "--python-exit-code", "1", "-P",
               str(HERE / "blender_render_vehicle.py"), "--", str(jf)]
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=900)
        if res.returncode != 0:
            print(f"{j['name']}: blender failed ({res.returncode})")
        else:
            done.append(j)
    jobs = done
    # contact sheets: 4 vehicles per sheet, 3 views each
    views = ["ThreeQuarter", "Side", "Top"]
    for n, chunk in enumerate([jobs[i:i + 4] for i in range(0, len(jobs), 4)], 1):
        W, H = 400, 300
        sheet = Image.new("RGB", (W * 3, (H + 22) * len(chunk)), (40, 40, 40))
        d = ImageDraw.Draw(sheet)
        for r, j in enumerate(chunk):
            d.text((6, r * (H + 22) + 4), j["name"], fill=(255, 255, 255))
            for c, v in enumerate(views):
                f = Path(j["out"]) / f"{v}.png"
                if f.exists():
                    sheet.paste(Image.open(f).convert("RGB").resize((W, H)), (c * W, r * (H + 22) + 22))
        sheet.save(out / f"sheet_{n}.png")
    print("done:", out)


if __name__ == "__main__":
    main()
