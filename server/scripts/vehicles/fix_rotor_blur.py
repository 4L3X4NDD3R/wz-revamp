"""Give a helicopter mod's rotor-blur discs GTA's own blur texture.

GTA's helicopters draw the spinning rotor with the "moving_rotor" / "moving_rotor2"
atomics textured with `cargobobrotorblack128` (semi-transparent, alpha ~240), a texture
the vehicle TXDs reach through their parent TXD. Some mods leave those materials
untextured with an opaque grey colour, which shows as big grey quads in game.

    python -I fix_rotor_blur.py <in.dff> <out.dff> [--txd <in.txd> <out.txd> <vanilla.txd>]

Every untextured material of the moving_rotor* atomics gets that texture and colour
(255, 255, 255, 240). Other parts are not touched.

GTA does not share that texture through vehicle.txd: every vanilla helicopter TXD
carries its own copy (cargobob, hunter, maverick...). So the mod's TXD needs it too:
--txd copies the native texture chunk from a vanilla TXD (e.g. cargobob.txd taken out
of gta3.img with vehicle_files.py --extract) into the mod's TXD.
"""
import copy
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "skins"))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import rwskin as rw  # noqa: E402
from render_vehicle import frames_world  # noqa: E402

BLUR_TEXTURE = b"cargobobrotorblack128"
BLUR_COLOR = (255, 255, 255, 240)
T_ATOMIC = 0x14


def padded(name: bytes) -> bytes:
    return name + b"\0" * (4 - len(name) % 4)


def main():
    src, dst = Path(sys.argv[1]), Path(sys.argv[2])
    raw = src.read_bytes()
    raw = raw[:12 + struct.unpack_from("<I", raw, 4)[0]]  # some mods pad after the clump
    tree = rw.load_tree(raw)
    names, _ = frames_world(tree)
    geoms = tree.find(rw.T_GEOMLIST).find_all(rw.T_GEOMETRY)

    # Any existing Texture chunk is a template (filter flags, empty mask, extension).
    template = None
    for g in geoms:
        for m in g.find(rw.T_MATLIST).find_all(rw.T_MATERIAL):
            if m.find(rw.T_TEXTURE) is not None:
                template = m.find(rw.T_TEXTURE)
                break
        if template:
            break
    if template is None:
        sys.exit("no textured material to copy a Texture chunk from")

    fixed = 0
    for at in tree.find_all(T_ATOMIC):
        fi, gi = struct.unpack_from("<II", at.find(rw.T_STRUCT).payload, 0)
        if not names[fi].lower().startswith("moving_rotor"):
            continue
        for m in geoms[gi].find(rw.T_MATLIST).find_all(rw.T_MATERIAL):
            if m.find(rw.T_TEXTURE) is not None:
                continue
            st = m.find(rw.T_STRUCT)
            p = bytearray(st.payload)
            p[4:8] = bytes(BLUR_COLOR)
            struct.pack_into("<i", p, 12, 1)  # textured
            st.payload = bytes(p)
            tex = copy.deepcopy(template)
            strings = tex.find_all(rw.T_STRING)
            strings[0].payload = padded(BLUR_TEXTURE)
            if len(strings) > 1:
                strings[1].payload = padded(b"")
            m.children.insert(m.children.index(st) + 1, tex)
            fixed += 1
        print(f"  {names[fi]}: done")
    dst.write_bytes(tree.serialize())
    print(f"{src.name}: {fixed} blur materials textured -> {dst}")

    if "--txd" in sys.argv:
        i = sys.argv.index("--txd")
        txd_in, txd_out, vanilla = (Path(p) for p in sys.argv[i + 1:i + 4])
        add_blur_texture(txd_in, txd_out, vanilla)


def _tree(path: Path) -> rw.Chunk:
    raw = path.read_bytes()
    return rw.load_tree(raw[:12 + struct.unpack_from("<I", raw, 4)[0]])


def _native_name(native: rw.Chunk) -> bytes:
    return native.find(rw.T_STRUCT).payload[8:40].split(b"\0")[0]


def add_blur_texture(txd_in: Path, txd_out: Path, vanilla: Path):
    blur = next((n for n in _tree(vanilla).find_all(rw.T_NATIVE) if _native_name(n) == BLUR_TEXTURE), None)
    if blur is None:
        sys.exit(f"{vanilla} has no {BLUR_TEXTURE.decode()}")
    t = _tree(txd_in)
    if all(_native_name(n) != BLUR_TEXTURE for n in t.find_all(rw.T_NATIVE)):
        st = t.find(rw.T_STRUCT)
        count, device = struct.unpack_from("<HH", st.payload, 0)
        st.payload = struct.pack("<HH", count + 1, device) + st.payload[4:]
        last = max(i for i, c in enumerate(t.children) if c.type == rw.T_NATIVE)
        t.children.insert(last + 1, blur)
    txd_out.write_bytes(t.serialize())
    print(f"{txd_in.name}: {BLUR_TEXTURE.decode()} added -> {txd_out}")


if __name__ == "__main__":
    main()
