"""Prepare a GTA SA weapon model (e.g. a replacement m4.dff/m4.txd) as a SA-MP custom object.

Custom weapons are AddSimpleModel objects attached to the player's hand, so the DFF must be a
single-atomic clump that 0.3.DL accepts:
  * frame names <= 24 characters ("FrameNode name was too long"),
  * texture names <= 31 characters (Error 44007),
  * one atomic (a "gunflash" atomic, if any, is dropped; trailing padding after the clump too).
Missing textures stop it unless --allow-missing.
The TXD is re-encoded as D3D9 DXT1/DXT3 with mipmaps, power-of-two, at most --max-tex px.
The mod's HUD icon (a texture named "<something>icon", e.g. m4icon) is kept as "wzicon":
warzone.asi draws it in the HUD while the variant is in hand. Put the printed TXD CRC32 in
clan_weapons.txd_crc. Many mods just carry GTA's own icon: pass the vanilla TXD(s) with
--vanilla-txd (vehicle_files.py --extract gta3.img m4 m4 DIR) and an icon identical to one of
theirs is dropped (no swap, nothing extra to download).

Usage: python -I prepare_weapon.py src.dff src.txd out_name [--out DIR] [--max-tex 512]
"""
import argparse
import struct
import zlib
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import rwskin as rw  # noqa: E402
from inspect_dff import T_ATOMIC, frames  # noqa: E402


# Texture name warzone.asi looks for (weapon_icons.rs).
ICON_NAME = "wzicon"


def pow2_floor(n: int) -> int:
    p = 1
    while p * 2 <= n:
        p *= 2
    return p


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("dff")
    ap.add_argument("txd")
    ap.add_argument("name")
    ap.add_argument("--out", default=".")
    ap.add_argument("--max-tex", type=int, default=512)
    ap.add_argument("--vanilla-txd", action="append", default=[],
                    help="GTA's TXD of the weapon (repeatable): drop the icon if it is the same")
    ap.add_argument("--icon", help="PNG to ship as the HUD icon (wzicon) when the mod has none of its own "
                    "(render_weapon_icon.py draws one from the model)")
    ap.add_argument("--allow-missing", action="store_true",
                    help="keep going when the DFF uses textures the TXD lacks (those parts draw untextured)")
    args = ap.parse_args()

    raw = Path(args.dff).read_bytes()
    # Some mods are padded with zeros after the clump; GTA ignores them, the parser does not.
    clump_size = 12 + struct.unpack_from("<I", raw, 4)[0]
    if clump_size < len(raw):
        print(f"  dropped {len(raw) - clump_size} trailing bytes after the clump")
        raw = raw[:clump_size]
    tree = rw.load_tree(raw)
    names, _ = frames(tree)

    # Weapon mods often carry GTA's muzzle-flash atomic ("gunflash"). As an attached object it
    # would always be drawn, so drop it (the atomic and, when it is the last one, its geometry).
    geomlist = tree.find(rw.T_GEOMLIST)
    for at in list(tree.find_all(T_ATOMIC)):
        frame_idx, geo_idx = struct.unpack_from("<II", at.find(rw.T_STRUCT).payload, 0)
        if len(tree.find_all(T_ATOMIC)) > 1 and "flash" in names[frame_idx].lower():
            tree.children.remove(at)
            cs = tree.find(rw.T_STRUCT)
            cs.payload = struct.pack("<I", struct.unpack_from("<I", cs.payload, 0)[0] - 1) + cs.payload[4:]
            geos = geomlist.find_all(rw.T_GEOMETRY)
            if geo_idx == len(geos) - 1:
                geomlist.children.remove(geos[-1])
                gs = geomlist.find(rw.T_STRUCT)
                gs.payload = struct.pack("<I", len(geos) - 1) + gs.payload[4:]
            print(f"  dropped muzzle-flash atomic on frame {names[frame_idx]!r}")
    atomics = tree.find_all(T_ATOMIC)
    problems = [f"frame name too long: {n!r}" for n in names if len(n) > 24]
    if len(atomics) != 1:
        problems.append(f"{len(atomics)} atomics (expected 1)")
    if problems:
        sys.exit("cannot use this DFF as a simple object: " + "; ".join(problems))

    # Older mods are saved with older RenderWare (e.g. 0x0C02FFFF = RW 3.3.0.2). GTA itself loads
    # them as weapon replacements, but SA-MP 0.3.DL refuses them as custom objects ("Failed to load
    # model ID"). Below RW 3.4 the Geometry struct carries 12 bytes of surface properties after the
    # header; drop them, then stamp everything as SA (the other chunks used here are identical).
    def lib_version(libid: int) -> int:
        return (((libid >> 14) & 0x3FF00) + 0x30000) | ((libid >> 16) & 0x3F)

    for g in tree.find(rw.T_GEOMLIST).find_all(rw.T_GEOMETRY):
        st = g.find(rw.T_STRUCT)
        if lib_version(st.version) < 0x34001:
            st.payload = st.payload[:16] + st.payload[28:]
            print(f"  geometry: dropped pre-3.4 surface properties (RW {hex(lib_version(st.version))})")

    old_versions = set()

    def restamp(node: rw.Chunk):
        if node.version != rw.RW_VERSION:
            old_versions.add(node.version)
            node.version = rw.RW_VERSION
        for child in node.children or []:
            restamp(child)

    restamp(tree)
    if old_versions:
        print(f"  RenderWare version {', '.join(hex(v) for v in sorted(old_versions))} -> {hex(rw.RW_VERSION)}")

    renamed = rw.sanitize_texture_names(tree)
    used = set()
    for g in tree.find(rw.T_GEOMLIST).find_all(rw.T_GEOMETRY):
        used.update(t.lower() for t in rw.material_textures(g) if t)

    vanilla_icons = []
    for vp in args.vanilla_txd:
        raw_v = Path(vp).read_bytes()
        raw_v = raw_v[:12 + struct.unpack_from("<I", raw_v, 4)[0]]  # gta3.img pads to sectors
        vanilla_icons += [t.rgba for t in rw.read_txd(raw_v) if t.name.lower().endswith("icon")]

    def same_as_vanilla(rgba) -> bool:
        a = np.asarray(Image.fromarray(rgba, "RGBA").resize((64, 64)), dtype=float)
        for v in vanilla_icons:
            b = np.asarray(Image.fromarray(v, "RGBA").resize((64, 64)), dtype=float)
            if np.abs(a - b).mean() < 3.0:
                return True
        return False

    textures = []
    icon = None
    for t in rw.read_txd(Path(args.txd).read_bytes()):
        name = t.name
        if name.lower() not in used:
            if icon is None and name.lower().endswith("icon") and (args.icon or same_as_vanilla(t.rgba)):
                print(f"  drop HUD icon {t.name!r}: " + ("replaced by --icon" if args.icon else "same as GTA's"))
                continue
            if icon is None and name.lower().endswith("icon"):
                icon = name
                name = ICON_NAME
                print(f"  keep HUD icon {t.name!r} as {ICON_NAME!r}")
            else:
                print(f"  drop unused texture {t.name!r}")
                continue
        h, w = t.rgba.shape[:2]
        tw, th = min(pow2_floor(w), args.max_tex), min(pow2_floor(h), args.max_tex)
        rgba = t.rgba
        if (tw, th) != (w, h):
            rgba = np.asarray(Image.fromarray(rgba, "RGBA").resize((tw, th), Image.LANCZOS))
        textures.append(rw.Texture(name[:31], t.mask[:31], t.filter_flags, np.ascontiguousarray(rgba), t.source))
        print(f"  texture {name!r}: {t.source} -> {tw}x{th}")
    if icon is None and args.icon:
        ic = np.asarray(Image.open(args.icon).convert("RGBA").resize((64, 64), Image.LANCZOS))
        textures.append(rw.Texture(ICON_NAME, "", 0x1102, np.ascontiguousarray(ic), "icon " + args.icon))
        icon = ICON_NAME
        print(f"  HUD icon {ICON_NAME!r} from {args.icon}")
    if icon is None:
        print("  no own HUD icon (none in the TXD, or the same as GTA's): the HUD keeps GTA's")
    missing = used - {t.name.lower() for t in textures}
    if missing:
        msg = f"textures used by the DFF but missing in the TXD: {sorted(missing)}"
        if not args.allow_missing:
            sys.exit(msg + " (--allow-missing to ship it anyway)")
        print("  warning: " + msg)

    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    dff_bytes = tree.serialize()
    txd_bytes = rw.build_txd(textures)
    (out / f"{args.name}.dff").write_bytes(dff_bytes)
    (out / f"{args.name}.txd").write_bytes(txd_bytes)
    geo = tree.find(rw.T_GEOMLIST).find_all(rw.T_GEOMETRY)[0]
    ntri = struct.unpack_from("<IIII", geo.find(rw.T_STRUCT).payload, 0)[1]
    print(f"{args.name}.dff {len(dff_bytes)} bytes ({ntri} tris), {args.name}.txd {len(txd_bytes)} bytes"
          + (f", renamed textures {renamed}" if renamed else ""))
    print(f"txd_crc = 0x{zlib.crc32(txd_bytes):08X}" + ("" if icon else " (no icon)"))


if __name__ == "__main__":
    main()
