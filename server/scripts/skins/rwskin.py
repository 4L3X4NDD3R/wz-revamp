"""RenderWare (GTA SA PC) helpers for custom ped skins: read/write DFF geometry and TXD textures.

Only the parts that depend on vertex/triangle counts are rebuilt (Geometry Struct, Bin Mesh PLG,
Skin PLG). Every other chunk (frames, HAnim, materials, effects, atomic plugins) is copied byte for
byte from the source file, so anything this module does not understand is preserved.
"""
import io
import struct
from dataclasses import dataclass, field
from typing import Dict, List, Optional

import numpy as np
from PIL import Image

RW_VERSION = 0x1803FFFF

CONTAINERS = {0x03, 0x06, 0x07, 0x08, 0x0E, 0x0F, 0x10, 0x14, 0x15, 0x16, 0x1A}
T_STRUCT, T_STRING, T_EXT, T_TEXTURE, T_MATERIAL, T_MATLIST = 0x01, 0x02, 0x03, 0x06, 0x07, 0x08
T_GEOMETRY, T_CLUMP, T_GEOMLIST, T_NATIVE, T_TXD = 0x0F, 0x10, 0x1A, 0x15, 0x16
T_SKIN, T_BINMESH = 0x116, 0x50E

GEO_PRELIT, GEO_NORMALS = 0x08, 0x10


# ---------------------------------------------------------------------------- chunk tree
@dataclass
class Chunk:
    type: int
    version: int
    payload: bytes = b""
    children: Optional[List["Chunk"]] = None

    def find(self, t: int) -> Optional["Chunk"]:
        return next((c for c in self.children or [] if c.type == t), None)

    def find_all(self, t: int) -> List["Chunk"]:
        return [c for c in self.children or [] if c.type == t]

    def serialize(self) -> bytes:
        body = b"".join(c.serialize() for c in self.children) if self.children is not None else self.payload
        return struct.pack("<III", self.type, len(body), self.version) + body


def parse_chunks(buf: bytes, off: int, end: int, parent: int = -1) -> List[Chunk]:
    out = []
    while off + 12 <= end:
        t, size, ver = struct.unpack_from("<III", buf, off)
        s, e = off + 12, off + 12 + size
        if e > end:
            raise ValueError(f"chunk 0x{t:x} at {off} overruns its parent ({e} > {end})")
        # Struct payloads are opaque. Extensions of FrameList hold leaf plugins (HAnim, Frame).
        if t in CONTAINERS and t != T_STRUCT:
            out.append(Chunk(t, ver, children=parse_chunks(buf, s, e, t)))
        else:
            out.append(Chunk(t, ver, payload=buf[s:e]))
        off = e
    if off != end:
        raise ValueError(f"{end - off} trailing bytes inside chunk 0x{parent:x}")
    return out


def load_tree(data: bytes) -> Chunk:
    roots = parse_chunks(data, 0, len(data))
    return roots[0]


# ---------------------------------------------------------------------------- DFF
@dataclass
class Skin:
    num_bones: int
    max_weights: int
    indices: np.ndarray        # (nv, 4) uint8
    weights: np.ndarray        # (nv, 4) float32
    matrices: bytes            # num_bones * 64 bytes, copied verbatim
    tail: bytes                # bytes after the matrices (split data), copied verbatim


@dataclass
class PedGeometry:
    flags: int
    positions: np.ndarray      # (nv, 3) float32
    normals: Optional[np.ndarray]
    uvs: np.ndarray            # (nv, 2) float32
    faces: np.ndarray          # (nt, 3) render order
    face_mat: np.ndarray       # (nt,) material index
    skin: Skin
    material_textures: List[Optional[str]] = field(default_factory=list)


@dataclass
class Dff:
    tree: Chunk
    geometry_chunk: Chunk
    geo: PedGeometry


def _string(chunk: Chunk) -> str:
    return chunk.payload.split(b"\0")[0].decode("latin1")


def material_textures(geometry: Chunk) -> List[Optional[str]]:
    matlist = geometry.find(T_MATLIST)
    count = struct.unpack_from("<I", matlist.find(T_STRUCT).payload, 0)[0]
    refs = struct.unpack_from(f"<{count}i", matlist.find(T_STRUCT).payload, 4)
    mats = matlist.find_all(T_MATERIAL)
    names: List[Optional[str]] = []
    it = iter(mats)
    for ref in refs:
        if ref >= 0:
            names.append(names[ref])
            continue
        mat = next(it)
        tex = mat.find(T_TEXTURE)
        names.append(_string(tex.find_all(T_STRING)[0]) if tex else None)
    return names


def read_dff(data: bytes) -> Dff:
    tree = load_tree(data)
    if tree.type != T_CLUMP:
        raise ValueError("not a Clump")
    geoms = tree.find(T_GEOMLIST).find_all(T_GEOMETRY)
    if len(geoms) != 1:
        raise ValueError(f"expected one geometry, found {len(geoms)}")
    g = geoms[0]
    p = g.find(T_STRUCT).payload
    flags, nt, nv, nmorph = struct.unpack_from("<IIII", p, 0)
    if flags & GEO_PRELIT:
        raise ValueError("prelit geometry not supported")
    num_uv = (flags >> 16) & 0xFF or (1 if flags & 0x04 else 0)
    if num_uv != 1 or nmorph != 1:
        raise ValueError(f"unsupported uv sets={num_uv} morph targets={nmorph}")
    off = 16
    uvs = np.frombuffer(p, "<f4", nv * 2, off).reshape(nv, 2).copy(); off += nv * 8
    raw = np.frombuffer(p, "<u2", nt * 4, off).reshape(nt, 4); off += nt * 8
    off += 16  # bounding sphere
    has_verts, has_normals = struct.unpack_from("<II", p, off); off += 8
    pos = np.frombuffer(p, "<f4", nv * 3, off).reshape(nv, 3).copy(); off += nv * 12
    normals = None
    if has_normals:
        normals = np.frombuffer(p, "<f4", nv * 3, off).reshape(nv, 3).copy(); off += nv * 12
    if off != len(p):
        raise ValueError(f"geometry struct has {len(p) - off} unparsed bytes")
    # Stored (v2, v1, material, v3); render order is (v1, v2, v3).
    faces = np.stack([raw[:, 1], raw[:, 0], raw[:, 3]], 1).astype(np.int64)
    face_mat = raw[:, 2].astype(np.int64)

    # The game draws from the Bin Mesh PLG. Some exporters leave every struct triangle on
    # material 0 and only the Bin Mesh carries the real material split, so prefer it.
    bin_mesh = g.find(T_EXT).find(T_BINMESH)
    if bin_mesh is not None:
        bm = bin_mesh.payload
        bm_flags, n_mesh, _ = struct.unpack_from("<III", bm, 0)
        if bm_flags == 0:
            o, f_list, m_list = 12, [], []
            for _ in range(n_mesh):
                cnt, mat = struct.unpack_from("<II", bm, o); o += 8
                f_list.append(np.frombuffer(bm, "<u4", cnt, o).reshape(-1, 3).astype(np.int64)); o += cnt * 4
                m_list.append(np.full(cnt // 3, mat, np.int64))
            faces, face_mat = np.concatenate(f_list), np.concatenate(m_list)

    sk = g.find(T_EXT).find(T_SKIN).payload
    nb, nu, mw, _ = struct.unpack_from("<BBBB", sk, 0)
    o = 4 + nu
    idx = np.frombuffer(sk, np.uint8, nv * 4, o).reshape(nv, 4).copy(); o += nv * 4
    w = np.frombuffer(sk, "<f4", nv * 4, o).reshape(nv, 4).copy(); o += nv * 16
    mats = sk[o:o + nb * 64]; o += nb * 64
    skin = Skin(nb, mw, idx, w, mats, sk[o:])
    geo = PedGeometry(flags, pos, normals, uvs, faces, face_mat, skin, material_textures(g))
    return Dff(tree, g, geo)


def sanitize_texture_names(tree: Chunk, limit: int = 31) -> List[str]:
    """Cut texture/mask names to RW's 31 chars. SA-MP 0.3.DL refuses models with longer ones
    ("Could not validate <crc>.dff"). Returns the names that were changed."""
    changed = []

    def walk(node: Chunk):
        for child in node.children or []:
            if child.type == T_TEXTURE:
                for s in child.find_all(T_STRING):
                    name = s.payload.split(b"\0")[0]
                    if len(name) > limit:
                        changed.append(name.decode("latin1"))
                        name = name[:limit]
                        s.payload = name + b"\0" * (4 - len(name) % 4)
            if child.children is not None:
                walk(child)

    walk(tree)
    return changed


def write_dff(src: Dff, geo: PedGeometry) -> bytes:
    nv, nt = len(geo.positions), len(geo.faces)
    if nv > 0xFFFF:
        raise ValueError("too many vertices for 16-bit indices")
    g = src.geometry_chunk
    raw = np.stack([geo.faces[:, 1], geo.faces[:, 0], geo.face_mat, geo.faces[:, 2]], 1).astype("<u2")
    center = (geo.positions.max(0) + geo.positions.min(0)) / 2
    radius = float(np.linalg.norm(geo.positions - center, axis=1).max())
    has_normals = geo.normals is not None
    parts = [
        struct.pack("<IIII", geo.flags, nt, nv, 1),
        geo.uvs.astype("<f4").tobytes(),
        raw.tobytes(),
        struct.pack("<ffffII", *center, radius, 1, int(has_normals)),
        geo.positions.astype("<f4").tobytes(),
    ]
    if has_normals:
        parts.append(geo.normals.astype("<f4").tobytes())
    g.find(T_STRUCT).payload = b"".join(parts)

    # Bin Mesh PLG: triangle lists, one per material that still has faces.
    meshes = []
    total = 0
    for m in range(int(geo.face_mat.max()) + 1):
        sel = geo.faces[geo.face_mat == m]
        if not len(sel):
            continue
        ind = sel.reshape(-1).astype("<u4")
        meshes.append(struct.pack("<II", len(ind), m) + ind.tobytes())
        total += len(ind)
    ext = g.find(T_EXT)
    ext.find(T_BINMESH).payload = struct.pack("<III", 0, len(meshes), total) + b"".join(meshes)

    s = geo.skin
    used = sorted(set(int(b) for b, wt in zip(s.indices.reshape(-1), s.weights.reshape(-1)) if wt > 0))
    ext.find(T_SKIN).payload = (
        struct.pack("<BBBB", s.num_bones, len(used), s.max_weights, 0) + bytes(used)
        + s.indices.astype(np.uint8).tobytes() + s.weights.astype("<f4").tobytes() + s.matrices + s.tail
    )
    sanitize_texture_names(src.tree)
    return src.tree.serialize()


# ---------------------------------------------------------------------------- DXT
def _rgb565(c: np.ndarray) -> np.ndarray:
    r = ((c >> 11) & 31) * 255 // 31
    g = ((c >> 5) & 63) * 255 // 63
    b = (c & 31) * 255 // 31
    return np.stack([r, g, b], -1).astype(np.int32)


def _decode_color_blocks(blk: np.ndarray, force_four: bool) -> np.ndarray:
    """blk: (n, 8) uint8 color blocks -> (n, 16, 4) RGBA."""
    c0 = blk[:, 0].astype(np.int32) | (blk[:, 1].astype(np.int32) << 8)
    c1 = blk[:, 2].astype(np.int32) | (blk[:, 3].astype(np.int32) << 8)
    p0, p1 = _rgb565(c0), _rgb565(c1)
    four = (c0 > c1) | force_four
    p2 = np.where(four[:, None], (2 * p0 + p1) // 3, (p0 + p1) // 2)
    p3 = np.where(four[:, None], (p0 + 2 * p1) // 3, 0)
    pal = np.stack([p0, p1, p2, p3], 1)                      # (n, 4, 3)
    alpha = np.full((len(blk), 4), 255, np.int32)
    alpha[~four, 3] = 0
    bits = blk[:, 4:8].astype(np.uint32)
    word = bits[:, 0] | (bits[:, 1] << 8) | (bits[:, 2] << 16) | (bits[:, 3] << 24)
    sel = (word[:, None] >> (2 * np.arange(16, dtype=np.uint32))) & 3   # (n, 16)
    rgb = np.take_along_axis(pal, sel[..., None].astype(np.int64).repeat(3, -1), 1)
    a = np.take_along_axis(alpha, sel.astype(np.int64), 1)
    return np.concatenate([rgb, a[..., None]], -1)


def decode_dxt(data: bytes, w: int, h: int, fourcc: str) -> np.ndarray:
    bw, bh = max(1, (w + 3) // 4), max(1, (h + 3) // 4)
    n = bw * bh
    if fourcc == "DXT1":
        blk = np.frombuffer(data, np.uint8, n * 8).reshape(n, 8)
        px = _decode_color_blocks(blk, False)
    elif fourcc == "DXT3":
        blk = np.frombuffer(data, np.uint8, n * 16).reshape(n, 16)
        px = _decode_color_blocks(blk[:, 8:], True)
        ab = blk[:, :8]
        nib = np.stack([ab & 15, ab >> 4], -1).reshape(n, 16).astype(np.int32)
        px[..., 3] = nib * 17
    elif fourcc == "DXT5":
        blk = np.frombuffer(data, np.uint8, n * 16).reshape(n, 16)
        px = _decode_color_blocks(blk[:, 8:], True)
        a0, a1 = blk[:, 0].astype(np.int32), blk[:, 1].astype(np.int32)
        pal = np.zeros((n, 8), np.int32)
        pal[:, 0], pal[:, 1] = a0, a1
        for i in range(1, 7):
            pal[:, i + 1] = np.where(a0 > a1, ((7 - i) * a0 + i * a1) // 7,
                                     np.where(i < 5, ((5 - i) * a0 + i * a1) // 5, 0))
        pal[:, 7] = np.where(a0 > a1, pal[:, 7], 255)
        bits = blk[:, 2:8].astype(np.uint64)
        word = np.zeros(n, np.uint64)
        for k in range(6):
            word |= bits[:, k] << np.uint64(8 * k)
        sel = ((word[:, None] >> (np.uint64(3) * np.arange(16, dtype=np.uint64))) & np.uint64(7)).astype(np.int64)
        px[..., 3] = np.take_along_axis(pal, sel, 1)
    else:
        raise ValueError(f"unsupported DXT {fourcc}")
    img = px.reshape(bh, bw, 4, 4, 4).transpose(0, 2, 1, 3, 4).reshape(bh * 4, bw * 4, 4)
    return img[:h, :w].astype(np.uint8)


def encode_dxt(rgba: np.ndarray, fourcc: str) -> bytes:
    h, w = rgba.shape[:2]
    pw, ph = max(4, (w + 3) // 4 * 4), max(4, (h + 3) // 4 * 4)
    if (pw, ph) != (w, h):
        pad = np.zeros((ph, pw, 4), np.uint8)
        pad[:h, :w] = rgba
        pad[h:, :w] = rgba[h - 1:h]
        pad[:, w:] = pad[:, w - 1:w]
        rgba = pad
    buf = io.BytesIO()
    Image.fromarray(rgba, "RGBA").save(buf, "DDS", pixel_format=fourcc)
    data = buf.getvalue()
    expected = (pw // 4) * (ph // 4) * (8 if fourcc == "DXT1" else 16)
    payload = data[128:]
    if len(payload) < expected:
        raise ValueError("unexpected DDS size from Pillow")
    return payload[:expected]


# ---------------------------------------------------------------------------- TXD
@dataclass
class Texture:
    name: str
    mask: str
    filter_flags: int
    rgba: np.ndarray
    source: str        # description of the original raster


def read_txd(data: bytes) -> List[Texture]:
    tree = load_tree(data)
    if tree.type != T_TXD:
        raise ValueError("not a texture dictionary")
    out = []
    for native in tree.find_all(T_NATIVE):
        p = native.find(T_STRUCT).payload
        platform, filt = struct.unpack_from("<II", p, 0)
        if platform not in (8, 9):
            raise ValueError(f"platform {platform} not supported (D3D8/D3D9 only)")
        name = p[8:40].split(b"\0")[0].decode("latin1")
        mask = p[40:72].split(b"\0")[0].decode("latin1")
        raster, d3d = struct.unpack_from("<II", p, 72)
        w, h, depth, levels, rtype, cflags = struct.unpack_from("<HHBBBB", p, 80)
        size = struct.unpack_from("<I", p, 88)[0]
        pix = p[92:92 + size]
        if platform == 8:
            # D3D8 (older mods): the field after the raster format is "has alpha" and
            # the last header byte is the DXT number (0 = uncompressed).
            if cflags in (1, 3, 5):
                d3d = struct.unpack("<I", f"DXT{cflags}".encode())[0]
            elif depth == 32:
                d3d = 21 if (raster & 0xF00) == 0x500 else 22   # 8888 / 888
            else:
                raise ValueError(f"texture {name}: unsupported D3D8 raster 0x{raster:x} depth {depth}")
        fourcc = struct.pack("<I", d3d).decode("latin1") if d3d > 0xFF else None
        if fourcc:
            rgba = decode_dxt(pix, w, h, fourcc)
        elif raster & 0x2000:
            pal = np.frombuffer(p, np.uint8, 1024, 88).reshape(256, 4)
            size = struct.unpack_from("<I", p, 88 + 1024)[0]
            ind = np.frombuffer(p, np.uint8, w * h, 92 + 1024).reshape(h, w)
            rgba = pal[ind][..., [0, 1, 2, 3]]
            fourcc = "PAL8"
        elif depth == 32:
            bgra = np.frombuffer(pix, np.uint8, w * h * 4).reshape(h, w, 4)
            rgba = bgra[..., [2, 1, 0, 3]].copy()
            if d3d == 22:  # X8R8G8B8: alpha unused
                rgba[..., 3] = 255
            fourcc = f"D3D{d3d}"
        else:
            raise ValueError(f"texture {name}: unsupported raster 0x{raster:x} depth {depth}")
        out.append(Texture(name, mask, filt, rgba, f"{w}x{h} {fourcc} mips{levels}"))
    return out


def build_txd(textures: List[Texture], min_mip: int = 4) -> bytes:
    natives = []
    for t in textures:
        a = t.rgba
        has_alpha = bool((a[..., 3] < 250).mean() > 0.001)
        fourcc = "DXT3" if has_alpha else "DXT1"
        raster = (0x300 if has_alpha else 0x200) | 0x8000   # 4444 / 565 + mipmaps
        h, w = a.shape[:2]
        levels, mips = [], Image.fromarray(a, "RGBA")
        lw, lh = w, h
        while True:
            levels.append(encode_dxt(np.asarray(mips.resize((lw, lh), Image.LANCZOS) if (lw, lh) != (w, h) else mips), fourcc))
            if lw <= min_mip or lh <= min_mip:
                break
            lw, lh = max(1, lw // 2), max(1, lh // 2)
        header = struct.pack(
            "<II32s32sIIHHBBBB", 9, t.filter_flags or 0x1106,
            t.name.encode("latin1")[:31].ljust(32, b"\0"), t.mask.encode("latin1")[:31].ljust(32, b"\0"),
            raster, struct.unpack("<I", fourcc.encode())[0], w, h, 16, len(levels), 4,
            (1 if has_alpha else 0) | 8,
        )
        body = b"".join(struct.pack("<I", len(lv)) + lv for lv in levels)
        natives.append(Chunk(T_NATIVE, RW_VERSION, children=[
            Chunk(T_STRUCT, RW_VERSION, payload=header + body), Chunk(T_EXT, RW_VERSION, children=[])]))
    tree = Chunk(T_TXD, RW_VERSION, children=[
        Chunk(T_STRUCT, RW_VERSION, payload=struct.pack("<HH", len(natives), 2)), *natives,
        Chunk(T_EXT, RW_VERSION, children=[])])
    return tree.serialize()
