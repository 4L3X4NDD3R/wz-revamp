#!/usr/bin/env python3
"""
build_royal_marine.py - Commando skin (green beret + MTP-style camo) for GTA:SA / open.mp.

Base body: vanilla `army` (ID 287). Head donor: vanilla `wmybar` (ID 177).
Uses the gtasa-ps2-skins skill engine (vanilla_rw_kitbash.py) for extraction, head graft and
RenderWare export, then applies recipe-specific edits:
  1. Beret: compress and tilt wmybar's flat-top hair toward the right ear and paint it rifle green
     with a black leather band and a small cap badge centred over the brow (the head UVs are mirrored).
  2. Camo: remap army's woodland clusters to a multicam/MTP palette, keeping per-texel shading.
  3. Gear: tint the black webbing olive and the back gear coyote, like the reference photo.
  4. Skin tone: match the body's neck skin to the donor head (project-wide requirement).

Usage:
    python build_royal_marine.py --game-dir "D:/Rockstar Games/Warzone GTA" --outdir ./out
"""

import argparse
import json
import os
import sys

import numpy as np
from PIL import Image

SKILL_SCRIPTS = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                             "..", "..", ".claude", "skills", "gtasa-ps2-skins", "scripts")
sys.path.insert(0, os.path.abspath(SKILL_SCRIPTS))
from vanilla_rw_kitbash import (  # noqa: E402
    open_img_archive, extract_img_entry, parse_ped_dff, read_txd_textures, graft_head,
    splice_atlas, remap_uvs, write_kitbash_dff, build_txd_8888, _smooth_normals,
)
from quantize_ps2_txd import apply_ps2_color_pipeline  # noqa: E402

BODY_MODEL, HEAD_MODEL = "army", "wmybar"
BASE_SKIN_ID = 287

# ---- Beret geometry (mesh space: X=up, Y=front, Z=left) ---------------------------------
HAIR_FLATTEN_FROM = 0.795   # hair above this height is compressed into the beret crown
HAIR_FLATTEN_KEEP = 0.45
BERET_TILT = 0.22           # drop toward the right ear (negative Z) per metre of lateral offset
BERET_BAND = {"front": 0.772, "back": 0.742, "side_slope": 0.10}  # lower edge of the beret

RIFLE_GREEN = np.array([44, 82, 50], float)
BAND_BLACK = np.array([34, 31, 27], float)
# wmybar's shaved side stripes and lightning bolt (texel box y0, y1, x0, x1 in its 128x256 texture)
WMYBAR_STRIPES = (160, 210, 44, 92)
BADGE_GOLD = np.array([176, 150, 84], float)

# ---- Camo remap: army woodland cluster centres -> MTP-like targets -----------------------
WOODLAND = np.array([[53, 44, 35], [55, 67, 51], [76, 61, 47], [108, 92, 67]], float)
MTP = np.array([[96, 80, 58], [98, 100, 66], [140, 130, 96], [172, 160, 122]], float)
CAMO_REGIONS = [(0, 144, 0, 68), (144, 232, 0, 48), (28, 96, 68, 96)]   # (y0, y1, x0, x1)
BACK_GEAR_REGIONS = [(136, 176, 48, 128), (96, 136, 96, 128), (28, 48, 96, 128)]
OLIVE = np.array([1.0, 1.04, 0.66])
COYOTE = np.array([1.0, 0.86, 0.62])


def _lum(rgb):
    return rgb @ np.array([0.299, 0.587, 0.114])


def erase_side_stripes(tex):
    """Fill wmybar's dark shaved-stripe texels with skin interpolated down each column."""
    out = tex.astype(float).copy()
    y0, y1, x0, x1 = WMYBAR_STRIPES
    for x in range(x0, x1):
        col = out[y0:y1, x]
        ok = _lum(col) > 95
        if ok.sum() < 2 or ok.all():
            continue
        idx = np.arange(len(col))
        for ch in range(3):
            col[~ok, ch] = np.interp(idx[~ok], idx[ok], col[ok, ch])
    return np.clip(out, 0, 255).astype(np.uint8)


def recolor_body(tex):
    """Woodland -> MTP-like camo, black webbing -> olive, back gear -> coyote."""
    out = tex.astype(float).copy()
    region = np.zeros(tex.shape[:2], bool)
    for y0, y1, x0, x1 in CAMO_REGIONS:
        region[y0:y1, x0:x1] = True
    px = out[region]
    lum = _lum(px)
    dark = lum < 38
    dist = ((px[:, None, :] - WOODLAND[None]) ** 2).sum(2)
    cls = dist.argmin(1)
    ratio = (lum / _lum(WOODLAND)[cls])[:, None]
    new = MTP[cls] * np.clip(ratio, 0.7, 1.3)
    new[dark] = OLIVE * (lum[dark, None] * 1.5 + 18)       # webbing / darkest blobs -> olive drab
    out[region] = new

    gear = np.zeros(tex.shape[:2], bool)
    for y0, y1, x0, x1 in BACK_GEAR_REGIONS:
        gear[y0:y1, x0:x1] = True
    gear &= _lum(out) < 70
    out[gear] = COYOTE * (_lum(out[gear])[:, None] * 2.2 + 40)
    return np.clip(out, 0, 255).astype(np.uint8)


def shape_beret(merged):
    """Compress the donor flat-top into a beret crown and tilt it over the right ear."""
    v = merged["vertices"]
    donor = merged["is_donor"]
    zc = 0.5 * (v[donor, 2].min() + v[donor, 2].max())
    top = donor & (v[:, 0] > HAIR_FLATTEN_FROM)
    v[top, 0] = HAIR_FLATTEN_FROM + (v[top, 0] - HAIR_FLATTEN_FROM) * HAIR_FLATTEN_KEEP
    upper = donor & (v[:, 0] > BERET_BAND["back"])
    w = np.clip((v[upper, 0] - BERET_BAND["back"]) / 0.06, 0, 1)
    v[upper, 0] -= BERET_TILT * np.clip(zc - v[upper, 2], 0, None) * w   # right side droops
    v[upper, 0] += 0.05 * np.clip(v[upper, 2] - zc, 0, None) * w          # left side rides higher
    merged["normals"] = _smooth_normals(v, merged["triangles"])
    return zc


def band_height(p, zc, y_mid):
    """Lower edge of the beret at a 3D point: higher at the brow, lower at the back/right."""
    front = np.clip((p[..., 1] - y_mid) / 0.09, -1, 1)
    base = BERET_BAND["back"] + (BERET_BAND["front"] - BERET_BAND["back"]) * (front + 1) / 2
    # The donor head texture is mirrored left/right, so the painted edge must be symmetric.
    return base - BERET_BAND["side_slope"] * np.abs(p[..., 2] - zc)


def paint_beret(atlas, merged, zc, rng):
    """Rasterize beret faces into UV space and paint felt, band and badge from 3D position."""
    v, uv, tris, donor = merged["vertices"], merged["uvs"], merged["triangles"], merged["is_donor"]
    H, W = atlas.shape[:2]
    y_mid = 0.5 * (v[donor, 1].min() + v[donor, 1].max())
    painted = np.zeros((H, W), bool)
    beret_faces = 0
    for t in tris:
        if not donor[t].all():
            continue
        p = v[t]
        if p[:, 0].mean() < band_height(p.mean(0), zc, y_mid).item() - 0.004:
            continue
        beret_faces += 1
        q = uv[t] * [W, H]
        x0, x1 = int(np.floor(q[:, 0].min())), int(np.ceil(q[:, 0].max())) + 1
        y0, y1 = int(np.floor(q[:, 1].min())), int(np.ceil(q[:, 1].max())) + 1
        gx, gy = np.meshgrid(np.arange(x0, x1) + .5, np.arange(y0, y1) + .5)
        den = (q[1, 1]-q[2, 1])*(q[0, 0]-q[2, 0]) + (q[2, 0]-q[1, 0])*(q[0, 1]-q[2, 1])
        if abs(den) < 1e-9:
            continue
        a = ((q[1, 1]-q[2, 1])*(gx-q[2, 0]) + (q[2, 0]-q[1, 0])*(gy-q[2, 1])) / den
        b = ((q[2, 1]-q[0, 1])*(gx-q[2, 0]) + (q[0, 0]-q[2, 0])*(gy-q[2, 1])) / den
        c = 1 - a - b
        inside = (a >= -0.35) & (b >= -0.35) & (c >= -0.35)   # dilate ~1 texel against seams
        pts = a[..., None]*p[0] + b[..., None]*p[1] + c[..., None]*p[2]
        edge = band_height(pts, zc, y_mid)
        for (iy, ix) in zip(*np.nonzero(inside)):
            X, Y = gx[iy, ix] - .5, gy[iy, ix] - .5
            X, Y = int(X) % W, int(Y) % H
            pt = pts[iy, ix]
            above = pt[0] - edge[iy, ix]
            if above < 0:
                continue  # below the beret line: keep the donor's hair/skin texel
            if above < 0.006:
                col = BAND_BLACK
            else:
                height = np.clip((pt[0] - edge[iy, ix]) / 0.07, 0, 1)
                col = RIFLE_GREEN * (0.82 + 0.28 * height)
                badge = (pt[1] > y_mid + 0.05) and (abs(pt[2] - zc) < 0.012) and (0.006 < above < 0.03)
                if badge:
                    col = BADGE_GOLD
            atlas[Y, X] = np.clip(col * rng.uniform(0.93, 1.07), 0, 255)
            painted[Y, X] = True
    return painted, beret_faces


def match_neck_tone(body_tex, head_tex, merged, body_uv, donor_uv):
    """Shift body skin texels (neck) toward the donor head's mean skin colour."""
    def skin_samples(tex, uvs):
        H, W = tex.shape[:2]
        xy = np.clip((uvs * [W, H]).astype(int), 0, [W - 1, H - 1])
        cols = tex[xy[:, 1], xy[:, 0]].astype(float)
        r, g, b = cols.T
        is_skin = (r > g) & (g > b) & (r - b > 30) & (r > 90)
        return cols[is_skin], xy[is_skin]
    head_cols, _ = skin_samples(head_tex, donor_uv)
    body_cols, body_xy = skin_samples(body_tex, body_uv)
    if len(head_cols) < 5 or len(body_cols) < 5:
        return body_tex, {"enabled": True, "note": "not enough skin samples", "texels_changed": 0}
    gain = np.median(head_cols, 0) / np.maximum(np.median(body_cols, 0), 1)
    out = body_tex.astype(float).copy()
    # Neck/face texels on army's atlas live in the lower-right face block.
    mask = np.zeros(body_tex.shape[:2], bool)
    mask[200:256, 52:128] = True
    r, g, b = out[..., 0], out[..., 1], out[..., 2]
    mask &= (r > g) & (g > b) & (r - b > 30) & (r > 80)
    out[mask] *= gain
    return np.clip(out, 0, 255).astype(np.uint8), {
        "enabled": True, "reference": "donor head (wmybar)",
        "head_median_rgb": np.median(head_cols, 0).round(1).tolist(),
        "body_median_rgb_before": np.median(body_cols, 0).round(1).tolist(),
        "gain": gain.round(3).tolist(), "texels_changed": int(mask.sum()),
    }


def build(game_dir, outdir, skin_name="royal_marine", seed=7):
    os.makedirs(outdir, exist_ok=True)
    rng = np.random.default_rng(seed)
    handle, table = open_img_archive(os.path.join(game_dir, "models", "gta3.img"))
    try:
        body = parse_ped_dff(extract_img_entry(handle, table, f"{BODY_MODEL}.dff"))
        body_tex = read_txd_textures(extract_img_entry(handle, table, f"{BODY_MODEL}.txd"))[0][1]
        donor = parse_ped_dff(extract_img_entry(handle, table, f"{HEAD_MODEL}.dff"))
        head_tex = read_txd_textures(extract_img_entry(handle, table, f"{HEAD_MODEL}.txd"))[0][1]
    finally:
        handle.close()

    head_tex = erase_side_stripes(head_tex)
    merged = graft_head(body, donor)
    zc = shape_beret(merged)
    dm = merged["is_donor"]

    body_tex = recolor_body(body_tex)
    body_tex, tone = match_neck_tone(body_tex, head_tex, merged, merged["uvs"][~dm], merged["uvs"][dm])

    atlas_img, mapping = splice_atlas(head_tex, body_tex, atlas_size=(512, 256))
    atlas = np.array(atlas_img)
    uvs = merged["uvs"].copy()
    uvs[dm] = remap_uvs(uvs[dm], mapping["donor"])
    uvs[~dm] = remap_uvs(uvs[~dm], mapping["body"])
    merged["uvs"] = uvs
    painted, beret_faces = paint_beret(atlas, merged, zc, rng)

    _pal, rgba = apply_ps2_color_pipeline(Image.fromarray(atlas), target_size=(512, 256), colors=256)
    final = np.asarray(rgba)[:, :, :3]
    Image.fromarray(final).save(os.path.join(outdir, f"{skin_name}_atlas.png"))

    dff_info = write_kitbash_dff(os.path.join(outdir, f"{skin_name}.dff"), body["frame_list_bytes"],
                                 merged, body["inv_matrices"], skin_name)
    with open(os.path.join(outdir, f"{skin_name}.txd"), "wb") as fh:
        fh.write(build_txd_8888(skin_name, final))

    report = {
        "skin_name": skin_name, "body_base": BODY_MODEL, "head_donor": HEAD_MODEL,
        "surgery": merged["stats"], "beret_faces": beret_faces, "beret_texels": int(painted.sum()),
        "skin_tone": tone, "dff": dff_info,
        "atlas_unique_colors": int(len(np.unique(final.reshape(-1, 3), axis=0))),
    }
    with open(os.path.join(outdir, f"{skin_name}_build.json"), "w", encoding="utf-8") as fh:
        json.dump(report, fh, indent=2)
    return report, merged, final


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[1])
    ap.add_argument("--game-dir", required=True)
    ap.add_argument("--outdir", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "out"))
    ap.add_argument("--skin-name", default="royal_marine")
    args = ap.parse_args()
    report, _, _ = build(args.game_dir, args.outdir, args.skin_name)
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
