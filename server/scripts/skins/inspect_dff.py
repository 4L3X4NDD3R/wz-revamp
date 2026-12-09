"""Print the structure of a RenderWare DFF (frames, atomics, geometries, textures) and a TXD.

Usage: python -I inspect_dff.py model.dff [model.txd]
"""
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import rwskin as rw  # noqa: E402

T_FRAMELIST, T_ATOMIC, T_FRAME = 0x0E, 0x14, 0x253F2FE


def frames(clump: rw.Chunk):
    fl = clump.find(T_FRAMELIST)
    count = struct.unpack_from("<I", fl.find(rw.T_STRUCT).payload, 0)[0]
    names = []
    for ext in fl.find_all(rw.T_EXT):
        node = next((c for c in ext.children if c.type == T_FRAME), None)
        names.append(node.payload.decode("latin1") if node else "")
    parents = [struct.unpack_from("<i", fl.find(rw.T_STRUCT).payload, 4 + i * 56 + 48)[0] for i in range(count)]
    return names, parents


def main():
    dff = Path(sys.argv[1]).read_bytes()
    clump = rw.load_tree(dff)
    print(f"clump version 0x{clump.version:08x}, size {len(dff)}")
    print("children:", [hex(c.type) for c in clump.children])
    names, parents = frames(clump)
    for i, (n, p) in enumerate(zip(names, parents)):
        print(f"  frame {i}: {n!r} ({len(n)} chars) parent {p}")
    geos = clump.find(rw.T_GEOMLIST).find_all(rw.T_GEOMETRY)
    for gi, g in enumerate(geos):
        flags, ntri, nv, nm = struct.unpack_from("<IIII", g.find(rw.T_STRUCT).payload, 0)
        texs = rw.material_textures(g)
        print(f"  geometry {gi}: flags 0x{flags:x} tris {ntri} verts {nv} textures {texs}")
        print(f"    ext plugins: {[hex(c.type) for c in g.find(rw.T_EXT).children]}")
    for a in clump.find_all(T_ATOMIC):
        frame, geo, aflags, _ = struct.unpack_from("<IIII", a.find(rw.T_STRUCT).payload, 0)
        print(f"  atomic: frame {frame} ({names[frame]!r}) geometry {geo} flags 0x{aflags:x}"
              f" ext {[hex(c.type) for c in a.find(rw.T_EXT).children]}")
    if len(sys.argv) > 2:
        for t in rw.read_txd(Path(sys.argv[2]).read_bytes()):
            print(f"  texture {t.name!r} ({len(t.name)} chars) mask {t.mask!r} {t.source}")


if __name__ == "__main__":
    main()
