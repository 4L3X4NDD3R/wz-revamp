"""Replace a helicopter mod's spinning-rotor discs with GTA's own blur disc.

GTA draws a fast-spinning rotor with the "moving_rotor" / "moving_rotor2" atomics: a
round, semi-transparent disc textured with `cargobobrotorblack128`. Some mods ship a
flat square there instead (hard-edged dark quad in game) or leave it untextured.
This takes the Cargobob's main disc (from a vanilla cargobob.dff, see
vehicle_files.py --extract), scales it to each mod disc's size and centre, and puts it
in place of the mod's geometry. It also pulls broken vertices (|coord| > 200, seen in
some mods; they stretch triangles across the sky) back to their geometry's centre.

    python -I rotor_disc.py <mod.dff> <vanilla_cargobob.dff> <out.dff>

The mod's TXD must carry `cargobobrotorblack128` (fix_rotor_blur.py --txd adds it).
"""
import copy
import struct
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "skins"))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import rwskin as rw  # noqa: E402
from render_vehicle import frames_world  # noqa: E402

T_ATOMIC = 0x14
BLUR_TEXTURE = b"cargobobrotorblack128"
BAD = 200.0


def load(path: Path) -> rw.Chunk:
    raw = path.read_bytes()
    return rw.load_tree(raw[:12 + struct.unpack_from("<I", raw, 4)[0]])


def layout(g: rw.Chunk):
    """(payload, offset of the positions, vertex count, offset of the bounding sphere)."""
    p = bytearray(g.find(rw.T_STRUCT).payload)
    flags, nt, nv, _ = struct.unpack_from("<IIII", p, 0)
    off = 16
    if flags & 0x08:
        off += nv * 4
    num_uv = (flags >> 16) & 0xFF or (1 if flags & 0x04 else 0)
    off += nv * 8 * num_uv + nt * 8
    sphere = off
    off += 16 + 8
    return p, off, nv, sphere


def positions(g: rw.Chunk) -> np.ndarray:
    p, off, nv, _ = layout(g)
    return np.frombuffer(bytes(p), "<f4", nv * 3, off).reshape(nv, 3).copy()


def set_positions(g: rw.Chunk, pos: np.ndarray):
    p, off, nv, sphere = layout(g)
    p[off:off + nv * 12] = pos.astype("<f4").tobytes()
    centre = (pos.min(0) + pos.max(0)) / 2
    radius = float(np.linalg.norm(pos - centre, axis=1).max())
    struct.pack_into("<4f", p, sphere, *centre.tolist(), radius)
    g.find(rw.T_STRUCT).payload = bytes(p)


def blur_materials(g: rw.Chunk):
    """Every material of the disc uses the blur texture (the Cargobob hub too)."""
    for m in g.find(rw.T_MATLIST).find_all(rw.T_MATERIAL):
        tex = m.find(rw.T_TEXTURE)
        if tex is not None:
            s = tex.find_all(rw.T_STRING)[0]
            s.payload = BLUR_TEXTURE + b"\0" * (4 - len(BLUR_TEXTURE) % 4)
        st = m.find(rw.T_STRUCT)
        p = bytearray(st.payload)
        p[4:8] = bytes((255, 255, 255, 240))
        st.payload = bytes(p)


def main():
    mod_path, vanilla_path, out_path = (Path(a) for a in sys.argv[1:4])
    mod, van = load(mod_path), load(vanilla_path)

    vnames, _ = frames_world(van)
    vgeoms = van.find(rw.T_GEOMLIST).find_all(rw.T_GEOMETRY)
    disc = None
    for at in van.find_all(T_ATOMIC):
        fi, gi = struct.unpack_from("<II", at.find(rw.T_STRUCT).payload, 0)
        if vnames[fi].lower() == "moving_rotor":
            disc = vgeoms[gi]
    if disc is None:
        sys.exit("no moving_rotor in the vanilla model")
    dpos = positions(disc)
    dlo, dhi = dpos.min(0), dpos.max(0)
    dcentre, dradius = (dlo + dhi) / 2, float(max(dhi[:2] - dlo[:2]) / 2)

    names, _ = frames_world(mod)
    geomlist = mod.find(rw.T_GEOMLIST)
    geoms = geomlist.find_all(rw.T_GEOMETRY)

    # Broken vertices first (any geometry).
    for gi, g in enumerate(geoms):
        try:
            pos = positions(g)
        except Exception:
            continue
        bad = ~np.isfinite(pos).all(1) | (np.abs(pos) > BAD).any(1)
        if bad.any():
            good = pos[~bad]
            pos[bad] = good.mean(0) if len(good) else 0
            set_positions(g, pos)
            print(f"  geometry {gi}: {int(bad.sum())} broken vertices pulled back")

    # frame index -> geometry of its atomic, by frame name
    by_frame = {}
    for at in mod.find_all(T_ATOMIC):
        fi, gi = struct.unpack_from("<II", at.find(rw.T_STRUCT).payload, 0)
        by_frame[names[fi].lower()] = (fi, gi)
    framelist = mod.find(0x0E).find(rw.T_STRUCT)

    replaced = 0
    for at in mod.find_all(T_ATOMIC):
        fi, gi = struct.unpack_from("<II", at.find(rw.T_STRUCT).payload, 0)
        name = names[fi].lower()
        if not name.startswith("moving_rotor"):
            continue
        new = copy.deepcopy(disc)
        static = by_frame.get(name.replace("moving_", "static_"))
        spos = positions(geoms[static[1]]) if static else None
        if name.endswith("2") and static and np.ptp(spos[:, 0]) < min(np.ptp(spos[:, 1]), np.ptp(spos[:, 2])):
            # GTA's second rotor (the tail rotor) spins about its frame's X axis. A tandem
            # rotor built flat in the static frame's YZ plane works only if the blur frame
            # has the same orientation: copy the static frame's matrix, then build the
            # disc in that YZ plane, centred on the spin axis.
            sp = bytearray(framelist.payload)
            src, dst = 4 + static[0] * 56, 4 + fi * 56
            sp[dst:dst + 48] = sp[src:src + 48]
            framelist.payload = bytes(sp)
            radius = float(np.sqrt(spos[:, 1] ** 2 + spos[:, 2] ** 2).max())
            x = float((spos[:, 0].min() + spos[:, 0].max()) / 2)
            d = (dpos - dcentre) * (radius / dradius)
            pos = np.stack([np.full(len(d), x), d[:, 0], d[:, 1]], 1)
            centre = np.array([x, 0.0, 0.0])
        else:
            old = positions(geoms[gi])
            lo, hi = old.min(0), old.max(0)
            if (hi[2] - lo[2]) > min(hi[:2] - lo[:2]):
                print(f"  {names[fi]}: not a horizontal disc, left as is")
                continue
            centre = (lo + hi) / 2
            radius = float(max(hi[:2] - lo[:2]) / 2)
            pos = (dpos - dcentre) * np.array([radius / dradius, radius / dradius, 1.0]) + centre
        set_positions(new, pos)
        blur_materials(new)
        idx = geomlist.children.index(geoms[gi])
        geomlist.children[idx] = new
        geoms[gi] = new
        replaced += 1
        print(f"  {names[fi]}: Cargobob disc, radius {radius:.2f} at {centre.round(2).tolist()}")
    out_path.write_bytes(mod.serialize())
    print(f"{mod_path.name}: {replaced} discs replaced -> {out_path}")


if __name__ == "__main__":
    main()
