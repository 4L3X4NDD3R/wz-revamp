"""Draw a HUD icon (white shaded silhouette in a dark rounded frame, like GTA's weapon icons)
from a weapon DFF, for mods that carry no icon of their own (or only GTA's).

Usage: python -I render_weapon_icon.py <weapon.dff> <out.png> [--flip] [--size 128]

Side view: the longest horizontal axis of the model runs left to right, Z is up. If the muzzle
ends up on the left, pass --flip. Feed the PNG to prepare_weapon.py --icon.
"""
import argparse
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent / "vehicles"))
import rwskin as rw  # noqa: E402
from render_vehicle import frames_world, read_geometry, T_ATOMIC  # noqa: E402


def load_mesh(path: Path):
    raw = path.read_bytes()
    raw = raw[:12 + struct.unpack_from("<I", raw, 4)[0]]
    tree = rw.load_tree(raw)
    names, world = frames_world(tree)
    geoms = tree.find(rw.T_GEOMLIST).find_all(rw.T_GEOMETRY)
    P, F, n = [], [], 0
    for at in tree.find_all(T_ATOMIC):
        fi, gi = struct.unpack_from("<II", at.find(rw.T_STRUCT).payload, 0)
        if "flash" in names[fi].lower():
            continue
        pos, _, faces, _ = read_geometry(geoms[gi])
        h = np.concatenate([pos, np.ones((len(pos), 1), np.float32)], 1) @ world[fi]
        P.append(h[:, :3])
        F.append(faces + n)
        n += len(pos)
    return np.concatenate(P), np.concatenate(F)


def rasterize(P2, Z, F, shade, size):
    """Z-buffered flat-shaded triangles; returns (shade image, mask)."""
    zb = np.full((size, size), np.inf, np.float32)
    img = np.zeros((size, size), np.float32)
    for tri, sh in zip(F, shade):
        x, y = P2[tri, 0], P2[tri, 1]
        z = Z[tri]
        x0, x1 = int(max(0, np.floor(x.min()))), int(min(size - 1, np.ceil(x.max())))
        y0, y1 = int(max(0, np.floor(y.min()))), int(min(size - 1, np.ceil(y.max())))
        if x1 < x0 or y1 < y0:
            continue
        d = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
        if abs(d) < 1e-9:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        w0 = ((y[1] - y[2]) * (gx - x[2]) + (x[2] - x[1]) * (gy - y[2])) / d
        w1 = ((y[2] - y[0]) * (gx - x[2]) + (x[0] - x[2]) * (gy - y[2])) / d
        w2 = 1 - w0 - w1
        inside = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
        zz = w0 * z[0] + w1 * z[1] + w2 * z[2]
        sub = zb[y0:y1 + 1, x0:x1 + 1]
        upd = inside & (zz < sub)
        sub[upd] = zz[upd]
        img[y0:y1 + 1, x0:x1 + 1][upd] = sh
    return img, np.isfinite(zb)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("dff")
    ap.add_argument("out")
    ap.add_argument("--flip", action="store_true")
    ap.add_argument("--size", type=int, default=128)
    args = ap.parse_args()

    P, F = load_mesh(Path(args.dff))
    ok = (F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])
    F = F[ok]
    ext = P.max(0) - P.min(0)
    long_axis = 0 if ext[0] >= ext[1] else 1            # horizontal axis of the side view
    depth_axis = 1 - long_axis
    H = P[:, long_axis].copy()
    if args.flip:
        H = -H
    V = P[:, 2]
    D = P[:, depth_axis]

    S = 4                                                # supersampling
    big = args.size * S
    inner = big * 0.86
    scale = inner / max(H.max() - H.min(), (V.max() - V.min()) * 1.0)
    cx, cy = (H.max() + H.min()) / 2, (V.max() + V.min()) / 2
    P2 = np.stack([(H - cx) * scale + big / 2, -(V - cy) * scale + big / 2], 1).astype(np.float32)

    # flat shading from a light up-left-front; normals in the (H, V, D) space
    Q = np.stack([H, V, D], 1)
    a, b, c = Q[F[:, 0]], Q[F[:, 1]], Q[F[:, 2]]
    nrm = np.cross(b - a, c - a)
    ln = np.linalg.norm(nrm, axis=1, keepdims=True)
    nrm = nrm / np.maximum(ln, 1e-9)
    nrm *= np.where(nrm[:, 2:3] < 0, -1, 1)              # face the viewer
    light = np.array([-0.35, 0.55, 0.75])
    light /= np.linalg.norm(light)
    shade = np.clip(0.55 + 0.45 * (nrm @ light), 0.35, 1.0)
    # per-vertex depth for the z-buffer: use the vertex depth along the viewing axis
    zv = (-D if depth_axis == 1 else D).astype(np.float32)
    img, mask = rasterize(P2, zv, F, shade, big)

    # outline: dark edge around the silhouette
    m = Image.fromarray((mask * 255).astype(np.uint8))
    edge = m.filter(ImageFilter.MaxFilter(S * 2 + 1))
    gray = (img * 255).astype(np.uint8)
    canvas = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    fr = ImageDraw.Draw(canvas)
    r = int(big * 0.14)
    fr.rounded_rectangle([S, S, big - S - 1, big - S - 1], r, fill=(0, 0, 0, 175), outline=(235, 235, 235, 255), width=S * 3)
    outline = Image.new("RGBA", (big, big), (0, 0, 0, 255))
    canvas.paste(outline, (0, 0), edge)
    body = Image.merge("RGBA", [Image.fromarray(gray)] * 3 + [m])
    canvas.alpha_composite(body)
    canvas.resize((args.size, args.size), Image.LANCZOS).save(args.out)
    print(f"{args.out}: {args.size}x{args.size} (long axis {'XY'[long_axis]}, {len(F)} tris)")


if __name__ == "__main__":
    main()
