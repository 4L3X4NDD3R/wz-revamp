"""Prepare map objects taken from a GTA SA map mod (dff + txd + col) for SA-MP 0.3.DL (AddSimpleModel).

    # layout from the mod's IPL -> Pawn (ids, CreateDynamicObject lines)
    python -I server/scripts/maps/custom_objects.py ipl <mod>.ipl --models chaes_1 ... --prefix wzm_chaes \
        --txd wzm_chaes --const WZM_CHAES --first-id -4001 --origin X Y Z --at X Y Z --rz 90

    python -I server/scripts/maps/custom_objects.py build <mod folder with dff/txd/col> \
        --models chaes_1 chaes_2 ... --prefix wzm_chaes --txd wzm_chaes --out server/models \
        [--replace-tex OLD=NEW ...] [--max-tex 1024] [--clip chaes_11:y<-5 ...]

For every model it writes <prefix>_<n>.dff, and one shared <txd>.txd for all of them:

- Geometry is rebuilt from its Bin Mesh (what GTA actually draws): vertices no triangle uses are
  dropped (map mods often carry tens of thousands) and the triangle list gets the Bin Mesh's
  material ids (some exporters leave them all 0).
- The model's own .col (COL1-3, one entry) is embedded in the clump as a Collision Model chunk
  (0x253F2FA): 0.3.DL takes the collision of a custom object from its dff.
- Textures the models use are merged into one TXD (duplicates across the mod's TXDs collapse),
  re-encoded as DXT1/DXT3 with mipmaps; the materials switch to trilinear filtering so the mips are
  used. Textures missing from every TXD can be pointed to another with --replace-tex.
- --clip NAME:y<-5[,x>3] keeps only the part inside those planes of a big model (geometry and collision, model space),
  for pieces where only part is wanted; the cut is left open.
- Checks: frame names <= 24 chars (0.3.DL refuses longer), < 65536 vertices per geometry.

Every model is downloaded by every player: keep the list to the pieces that matter.
"""
import argparse
import math
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "skins"))
import rwskin as rw  # noqa: E402

T_FRAMELIST, T_ATOMIC, T_FRAME, T_COLLISION = 0x0E, 0x14, 0x253F2FE, 0x253F2FA


def first_chunk(data: bytes) -> bytes:
    """Map mods ripped from .img archives often carry padding after the clump."""
    return data[:12 + struct.unpack_from("<I", data, 4)[0]]


def parse_clip(text):
    """'y<-5' / 'x>10,y<132': keep only the part of the model inside every plane (model space)."""
    out = []
    for part in text.split(","):
        for op in ("<", ">"):
            if op in part:
                axis, value = part.split(op)
                out.append(("xyz".index(axis.strip()), op, float(value)))
                break
        else:
            raise ValueError(f"bad clip {part!r}")
    return out


def inside(points, clip):
    ok = np.ones(len(points), bool)
    for axis, op, value in clip or []:
        ok &= points[:, axis] < value if op == "<" else points[:, axis] > value
    return ok


def rebuild_geometry(g: rw.Chunk, clip=None):
    st = g.find(rw.T_STRUCT)
    p = st.payload
    flags, ntri, nv, nmorph = struct.unpack_from("<IIII", p, 0)
    if flags & 0x01000000:
        raise ValueError("native geometry not supported")
    if nmorph != 1:
        raise ValueError(f"{nmorph} morph targets not supported")
    off = 16
    prelit = None
    if flags & rw.GEO_PRELIT:
        prelit = np.frombuffer(p, np.uint8, nv * 4, off).reshape(nv, 4); off += nv * 4
    nuv = (flags >> 16) & 0xFF or (2 if flags & 0x80 else (1 if flags & 0x04 else 0))
    uvs = []
    for _ in range(nuv):
        uvs.append(np.frombuffer(p, "<f4", nv * 2, off).reshape(nv, 2)); off += nv * 8
    off += ntri * 8                                   # old triangle list, rebuilt from the Bin Mesh
    off += 16                                         # bounding sphere (kept)
    sphere = p[off - 16:off]
    has_v, has_n = struct.unpack_from("<II", p, off); off += 8
    verts = np.frombuffer(p, "<f4", nv * 3, off).reshape(nv, 3); off += nv * 12
    normals = None
    if has_n:
        normals = np.frombuffer(p, "<f4", nv * 3, off).reshape(nv, 3); off += nv * 12

    ext = g.find(rw.T_EXT)
    bm = ext.find(rw.T_BINMESH)
    b = bm.payload
    bflags, nmesh, _ = struct.unpack_from("<III", b, 0)
    if bflags != 0:
        raise ValueError("triangle strips not supported")
    o = 12
    meshes = []
    for _ in range(nmesh):
        n, mat = struct.unpack_from("<II", b, o); o += 8
        meshes.append((mat, np.frombuffer(b, "<u4", n, o).astype(np.int64))); o += n * 4

    if clip is not None:
        ok = inside(verts, clip)
        meshes = [(mat, t.reshape(-1, 3)[ok[t.reshape(-1, 3)].all(1)].reshape(-1)) for mat, t in meshes]
        meshes = [m for m in meshes if len(m[1])]
    used = np.unique(np.concatenate([m[1] for m in meshes]))
    remap = np.full(nv, -1, np.int64); remap[used] = np.arange(len(used))
    if len(used) > 0xFFFF:
        raise ValueError(f"{len(used)} vertices (max 65535)")
    tris = []
    for mat, idx in meshes:
        t = remap[idx].reshape(-1, 3)
        tris.append(np.column_stack([t[:, 1], t[:, 0], np.full(len(t), mat), t[:, 2]]))
    tri = np.vstack(tris).astype("<u2")

    out = [struct.pack("<IIII", flags, len(tri), len(used), 1)]
    if prelit is not None:
        out.append(prelit[used].tobytes())
    for uv in uvs:
        out.append(uv[used].astype("<f4").tobytes())
    out.append(tri.tobytes())
    out.append(sphere + struct.pack("<II", has_v, has_n))
    out.append(verts[used].astype("<f4").tobytes())
    if normals is not None:
        out.append(normals[used].astype("<f4").tobytes())
    st.payload = b"".join(out)

    nb = [struct.pack("<III", 0, len(meshes), sum(len(m[1]) for m in meshes))]
    for mat, idx in meshes:
        nb.append(struct.pack("<II", len(idx), mat) + remap[idx].astype("<u4").tobytes())
    bm.payload = b"".join(nb)
    return nv, len(used), len(tri)


def fix_materials(g: rw.Chunk, replace: dict):
    """Trilinear filtering (uses the mips we build) and texture renames. Returns texture names."""
    names = set()
    for mat in g.find(rw.T_MATLIST).find_all(rw.T_MATERIAL):
        tex = mat.find(rw.T_TEXTURE)
        if not tex:
            continue
        s = tex.find(rw.T_STRUCT)
        v = struct.unpack_from("<I", s.payload, 0)[0]
        s.payload = struct.pack("<I", (v & ~0xFF) | 0x06) + s.payload[4:]
        strings = tex.find_all(rw.T_STRING)
        name = strings[0].payload.split(b"\0")[0].decode("latin1")
        new = replace.get(name.lower(), name)
        if new != name:
            raw = new.encode("latin1") + b"\0"
            strings[0].payload = raw + b"\0" * (-len(raw) % 4)
        names.add(new.lower())
    return names


def frame_names(clump: rw.Chunk):
    out = []
    for e in clump.find(T_FRAMELIST).find_all(rw.T_EXT):
        node = next((c for c in e.children if c.type == T_FRAME), None)
        out.append(node.payload.decode("latin1") if node else "")
    return out


def read_col(path: Path) -> bytes:
    d = path.read_bytes()
    if d[:3] != b"COL":
        raise ValueError(f"{path.name}: not a collision file")
    size = struct.unpack_from("<I", d, 4)[0]
    if len(d) > 8 + size and d[8 + size:8 + size + 3] == b"COL":
        raise ValueError(f"{path.name}: more than one collision entry")
    return d[:8 + size]


def clip_col(col: bytes, clip) -> bytes:
    """Keep the collision on one side of the clip plane (spheres, boxes, faces); drops face groups
    and the shadow mesh, recomputes the bounds. COL2/COL3 only."""
    fourcc = col[:4]
    if fourcc not in (b"COL2", b"COL3"):
        raise ValueError(f"clip needs COL2/COL3, got {fourcc!r}")
    name, mid = col[8:30], col[30:32]
    ns, nb, nf, nl, _, flags, os_, ob, _, ov, of, _ = struct.unpack_from("<HHHBBIIIIIII", col, 72)
    base = 4
    sph = [col[base + os_ + i * 20: base + os_ + i * 20 + 20] for i in range(ns)]
    box = [col[base + ob + i * 28: base + ob + i * 28 + 28] for i in range(nb)]
    faces = np.frombuffer(col, "<u2", nf * 4, base + of).reshape(nf, 4)
    nverts = int(faces[:, :3].max()) + 1 if nf else 0
    verts = np.frombuffer(col, "<i2", nverts * 3, base + ov).reshape(nverts, 3)
    vf = verts / 128.0
    sph = [x for x in sph if inside(np.array([struct.unpack_from("<3f", x)]), clip)[0]]
    box = [x for x in box if inside(np.array([struct.unpack_from("<3f", x, 0), struct.unpack_from("<3f", x, 12)]), clip).all()]
    ok = inside(vf, clip)
    faces = faces[ok[faces[:, :3].astype(int)].all(1)]
    used = np.unique(faces[:, :3]) if len(faces) else np.zeros(0, int)
    remap = np.zeros(max(nverts, 1), np.int64); remap[used] = np.arange(len(used))
    faces = faces.copy(); faces[:, :3] = remap[faces[:, :3]]
    verts = verts[used]
    pts = [verts / 128.0] + [np.array([struct.unpack_from("<3f", x)]) for x in sph] +           [np.array([struct.unpack_from("<3f", x, 0), struct.unpack_from("<3f", x, 12)]) for x in box]
    pts = np.vstack([q for q in pts if len(q)])
    lo, hi = pts.min(0), pts.max(0)
    center = (lo + hi) / 2
    radius = float(np.linalg.norm(hi - center))
    body = bytearray()
    hdr_size = 40 + 36 + (12 if fourcc == b"COL3" else 0)
    cur = 4 + 22 + 2 + hdr_size                    # offsets count from after the fourcc
    o_s = cur; cur += 20 * len(sph)
    o_b = cur; cur += 28 * len(box)
    o_v = cur; cur += 6 * len(verts); cur += (-cur) % 4
    o_f = cur; cur += 8 * len(faces)
    flags = (flags & ~(0x08 | 0x10)) | (0x02 if len(sph) + len(box) + len(faces) else 0)
    body += name + mid + struct.pack("<3f3f3ff", *lo, *hi, *center, radius)
    body += struct.pack("<HHHBBIIIIIII", len(sph), len(box), len(faces), 0, 0, flags, o_s, o_b, 0, o_v, o_f, 0)
    if fourcc == b"COL3":
        body += struct.pack("<III", 0, 0, 0)
    body += b"".join(sph) + b"".join(box) + verts.astype("<i2").tobytes()
    body += bytes(-len(body) % 4)
    body += faces.astype("<u2").tobytes()
    return fourcc + struct.pack("<I", len(body)) + bytes(body)


def build(a):
    src, out = Path(a.src), Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    replace = {k.lower(): v for k, v in (r.split("=", 1) for r in a.replace_tex)}
    clips = {k: parse_clip(v) for k, v in (c.split(":", 1) for c in a.clip)}
    wanted, problems = set(), []
    for name in a.models:
        clump = rw.load_tree(first_chunk((src / f"{name}.dff").read_bytes()))
        for fn in frame_names(clump):
            if len(fn) > 24:
                problems.append(f"{name}: frame name {fn!r} longer than 24")
        before = after = tris = 0
        for g in clump.find(rw.T_GEOMLIST).find_all(rw.T_GEOMETRY):
            nb, na, nt = rebuild_geometry(g, clips.get(name))
            before, after, tris = before + nb, after + na, tris + nt
            wanted |= fix_materials(g, replace)
        ext = clump.find(rw.T_EXT)
        if ext.find(T_COLLISION):
            col_note = "own collision kept"
        else:
            col_path = src / f"{name}.col"
            if col_path.exists():
                col = read_col(col_path)
                if name in clips:
                    col = clip_col(col, clips[name])
                ext.children.append(rw.Chunk(T_COLLISION, rw.RW_VERSION, payload=col))
                col_note = f"collision {col_path.name} embedded"
            else:
                col_note = "NO COLLISION"
                problems.append(f"{name}: no collision")
        # Round-trip check before writing.
        data = clump.serialize()
        rw.load_tree(data)
        dst = out / f"{a.prefix}_{name.split('_')[-1]}.dff"
        dst.write_bytes(data)
        print(f"{dst.name}: {tris} tris, vertices {before} -> {after}, {len(data) // 1024} KB, {col_note}")

    found = {}
    for t in sorted(src.glob("*.txd")):
        try:
            for tex in rw.read_txd(first_chunk(t.read_bytes())):
                found.setdefault(tex.name.lower(), tex)
        except ValueError as e:
            print(f"  skipping {t.name}: {e}")
    textures = []
    for name in sorted(wanted):
        tex = found.get(name)
        if tex is None:
            problems.append(f"texture {name} not found in any TXD (use --replace-tex)")
            continue
        h, w = tex.rgba.shape[:2]
        scale = max(1, max(w, h) // a.max_tex)
        if scale > 1:
            img = Image.fromarray(tex.rgba, "RGBA").resize((w // scale, h // scale), Image.LANCZOS)
            tex.rgba = np.asarray(img)
        textures.append(tex)
    txd = out / f"{a.txd}.txd"
    txd.write_bytes(rw.build_txd(textures))
    print(f"{txd.name}: {len(textures)} textures, {txd.stat().st_size // 1024} KB")
    for p in problems:
        print("PROBLEM:", p)
    return 1 if problems else 0


def ipl_rows(path):
    rows = {}
    for line in Path(path).read_text(encoding="latin1").replace("\r", "").split("\n"):
        r = [x.strip() for x in line.split(",")]
        if len(r) >= 10 and r[0].lstrip("-").isdigit():
            rows.setdefault(r[1].lower(), []).append(list(map(float, r[3:10])))
    return rows


def ipl(a):
    """Pawn for the mod's own layout (IPL inst lines), moved and turned around Z."""
    rows = ipl_rows(a.ipl)
    ca, sa = math.cos(math.radians(a.rz)), math.sin(math.radians(a.rz))
    ox, oy, oz = a.origin
    tx, ty, tz = a.at
    reg, objs = [], []
    for i, name in enumerate(a.models):
        const = f"{a.const}_{name.split('_')[-1]}"
        reg.append(f"#define {const} ({a.first_id - i})")
        reg.append(f"    // AddSimpleModel(-1, MAPS_MODEL_FALLBACK, {const}, \"{a.prefix}_{name.split('_')[-1]}.dff\", \"{a.txd}.txd\")")
        for x, y, z, qx, qy, qz, qw in rows.get(name.lower(), []):
            if abs(qx) > 1e-4 or abs(qy) > 1e-4:
                print(f"// WARNING {name}: tilted (qx {qx}, qy {qy}), only Z is converted", file=sys.stderr)
            # IPL quaternions are stored conjugated: SA-MP rz = -2 atan2(qz, qw).
            rz = (-math.degrees(2 * math.atan2(qz, qw)) + a.rz) % 360
            dx, dy = x - ox, y - oy
            nx, ny, nz = tx + dx * ca - dy * sa, ty + dx * sa + dy * ca, tz + (z - oz)
            objs.append(f"    CreateDynamicObject({const}, {nx:.3f}, {ny:.3f}, {nz:.3f}, 0.0, 0.0, {rz:.3f}, "
                        f"-1, -1, -1, {a.stream:.1f}, {a.stream:.1f});")
    print("\n".join(reg))
    print()
    print("\n".join(objs))


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("ipl", help="Pawn placement from the mod's IPL")
    p.add_argument("ipl")
    p.add_argument("--models", nargs="+", required=True)
    p.add_argument("--prefix", required=True)
    p.add_argument("--txd", required=True)
    p.add_argument("--const", required=True, help="Pawn constant prefix, e.g. WZM_CHAES")
    p.add_argument("--first-id", type=int, required=True, help="first custom model id (negative, counts down)")
    p.add_argument("--origin", nargs=3, type=float, required=True, help="point of the mod's layout that goes to --at")
    p.add_argument("--at", nargs=3, type=float, required=True)
    p.add_argument("--rz", type=float, default=0.0)
    p.add_argument("--stream", type=float, default=600.0)
    p = sub.add_parser("build")
    p.add_argument("src")
    p.add_argument("--models", nargs="+", required=True)
    p.add_argument("--prefix", required=True)
    p.add_argument("--txd", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--replace-tex", nargs="*", default=[])
    p.add_argument("--max-tex", type=int, default=1024)
    p.add_argument("--clip", nargs="*", default=[], help="NAME:y<-5[,x>3...] keeps only that part of a model (model space)")
    a = ap.parse_args()
    sys.exit(build(a) if a.cmd == "build" else ipl(a))


if __name__ == "__main__":
    main()
