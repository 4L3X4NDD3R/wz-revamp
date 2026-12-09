"""Shrink heavy custom GTA SA ped skins (DFF + TXD) and render before/after comparisons.

    python optimize_skins.py <input dir> <output dir> [--target-tris 10000] [--max-tex 512] [--only name ...]

- DFF: decimated in Blender (weights, UVs and materials kept); every non-geometry chunk copied as is.
- TXD: only textures referenced by the model, at most --max-tex px, DXT1 (DXT3 if alpha) with mipmaps.
- Originals are never modified. Renders come from the files actually written.
"""
import argparse
import json
import subprocess
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import rwskin  # noqa: E402

BLENDER = Path.home() / "Tools/blender-4.2.23-windows-x64/blender.exe"


def run_blender(script, *args, timeout=1800):
    cmd = [str(BLENDER), "-b", "--factory-startup", "--python-exit-code", "1", "-P", str(HERE / script), "--", *map(str, args)]
    res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    if res.returncode != 0:
        raise RuntimeError(f"blender {script} failed:\n{res.stdout[-3000:]}\n{res.stderr[-3000:]}")
    return res.stdout


def dump_mesh(path, geo):
    np.savez(path, positions=geo.positions, faces=geo.faces, face_mat=geo.face_mat, uvs=geo.uvs,
             bone_idx=geo.skin.indices, bone_w=geo.skin.weights, num_mats=len(geo.material_textures))


def export_textures(textures, folder):
    folder.mkdir(parents=True, exist_ok=True)
    out = {}
    for t in textures:  # later entries win, like RW's head-inserted texture list
        f = folder / f"{t.name.lower()}.png"
        Image.fromarray(t.rgba, "RGBA").save(f)
        out[t.name.lower()] = str(f)
    return out


def texture_jobs(geo, tex_files):
    return {str(m): tex_files.get((name or "").lower(), "") for m, name in enumerate(geo.material_textures)}


def _pow2_floor(n):
    p = 4
    while p * 2 <= n:
        p *= 2
    return p


def shrink(rgba, max_dim):
    # Power-of-two sides only (older GPUs and SA's mip chain expect them), capped at max_dim.
    h, w = rgba.shape[:2]
    w, h = _pow2_floor(w), _pow2_floor(h)
    while max(w, h) > max_dim:
        w, h = max(4, w // 2), max(4, h // 2)
    if (w, h) == rgba.shape[1::-1]:
        return rgba
    return np.asarray(Image.fromarray(rgba, "RGBA").resize((w, h), Image.LANCZOS))


def contact_sheet(name, before_dir, after_dir, stats, out_file):
    views = ["Front", "ThreeQuarter", "Side", "Back"]
    tiles = [[Image.open(d / f"{v}.png").convert("RGB") for v in views] for d in (before_dir, after_dir)]
    tw, th = tiles[0][0].size
    pad = 36
    sheet = Image.new("RGB", (tw * 4, (th + pad) * 2), (24, 26, 22))
    draw = ImageDraw.Draw(sheet)
    labels = [f"ANTES  {stats['tris_before']:,} tris  DFF {stats['dff_before_kb']:,} KB  TXD {stats['txd_before_kb']:,} KB",
              f"DESPUES  {stats['tris_after']:,} tris  DFF {stats['dff_after_kb']:,} KB  TXD {stats['txd_after_kb']:,} KB"]
    for r, row in enumerate(tiles):
        y = r * (th + pad)
        draw.text((10, y + 10), f"{name}   {labels[r]}", fill=(230, 223, 200))
        for c, img in enumerate(row):
            sheet.paste(img, (c * tw, y + pad))
    sheet.save(out_file)


def process(name, src_dir, out_dir, work, target, max_tex):
    t0 = time.time()
    dff_in, txd_in = src_dir / f"{name}.dff", src_dir / f"{name}.txd"
    src = rwskin.read_dff(dff_in.read_bytes())
    textures = rwskin.read_txd(txd_in.read_bytes())
    w = work / name
    w.mkdir(parents=True, exist_ok=True)

    # Decimate in Blender.
    dump_mesh(w / "before.npz", src.geo)
    log = run_blender("blender_decimate.py", w / "before.npz", w / "decimated.npz", target)
    dec = np.load(w / "decimated.npz")
    nv = len(dec["positions"])
    geo = rwskin.PedGeometry(
        flags=src.geo.flags, positions=dec["positions"].astype(np.float32),
        normals=dec["normals"].astype(np.float32) if src.geo.normals is not None else None,
        uvs=dec["uvs"].astype(np.float32), faces=dec["faces"].astype(np.int64), face_mat=dec["face_mat"].astype(np.int64),
        skin=rwskin.Skin(src.geo.skin.num_bones, src.geo.skin.max_weights, dec["bone_idx"], dec["bone_w"],
                         src.geo.skin.matrices, src.geo.skin.tail),
        material_textures=src.geo.material_textures)
    dff_bytes = rwskin.write_dff(rwskin.read_dff(dff_in.read_bytes()), geo)

    # Textures: keep the referenced ones (last duplicate wins), shrink, recompress.
    used = {(n or "").lower() for n in src.geo.material_textures if n}
    by_name = {}
    for t in textures:
        if t.name.lower() in used:
            by_name[t.name.lower()] = t
    kept = [rwskin.Texture(t.name, t.mask, t.filter_flags, shrink(t.rgba, max_tex), t.source) for t in by_name.values()]
    dropped = sorted({t.name for t in textures} - {t.name for t in kept})
    missing = sorted(used - set(by_name))
    txd_bytes = rwskin.build_txd(kept)

    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / f"{name}.dff").write_bytes(dff_bytes)
    (out_dir / f"{name}.txd").write_bytes(txd_bytes)

    # Re-read what was written; renders and checks use the output files.
    after = rwskin.read_dff((out_dir / f"{name}.dff").read_bytes())
    after_tex = rwskin.read_txd((out_dir / f"{name}.txd").read_bytes())
    dump_mesh(w / "after.npz", after.geo)
    wsum = after.geo.skin.weights.sum(1)
    checks = {
        "faces_in_range": bool(after.geo.faces.max() < len(after.geo.positions)),
        "weights_normalized": bool(np.allclose(wsum[wsum > 0], 1, atol=1e-3)),
        "unweighted_vertices": int((wsum == 0).sum()),
        "materials_kept": int(len(np.unique(after.geo.face_mat))),
        "materials_before": int(len(np.unique(src.geo.face_mat))),
    }
    stats = {
        "tris_before": len(src.geo.faces), "tris_after": len(after.geo.faces),
        "verts_before": len(src.geo.positions), "verts_after": len(after.geo.positions),
        "dff_before_kb": dff_in.stat().st_size // 1024, "dff_after_kb": len(dff_bytes) // 1024,
        "txd_before_kb": txd_in.stat().st_size // 1024, "txd_after_kb": len(txd_bytes) // 1024,
        "textures_before": len(textures), "textures_after": len(kept),
        "dropped_textures": dropped, "missing_textures": missing, "checks": checks,
        "seconds": round(time.time() - t0, 1),
    }
    jobs = [
        {"mesh": str(w / "before.npz"), "textures": texture_jobs(src.geo, export_textures(textures, w / "tex_before")),
         "out": str(w / "render_before")},
        {"mesh": str(w / "after.npz"), "textures": texture_jobs(after.geo, export_textures(after_tex, w / "tex_after")),
         "out": str(w / "render_after")},
    ]
    return stats, jobs


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("out")
    ap.add_argument("--target-tris", type=int, default=10000)
    ap.add_argument("--max-tex", type=int, default=512)
    ap.add_argument("--only", nargs="*")
    ap.add_argument("--work", default=None)
    a = ap.parse_args()
    src, out = Path(a.src), Path(a.out)
    work = Path(a.work) if a.work else out / "_trabajo"
    preview = out / "comparaciones"
    preview.mkdir(parents=True, exist_ok=True)
    names = a.only or sorted(p.stem for p in src.glob("*.dff"))
    report, all_jobs = {}, []
    for name in names:
        stats, jobs = process(name, src, out, work, a.target_tris, a.max_tex)
        report[name] = stats
        all_jobs += jobs
        print(f"{name}: tris {stats['tris_before']} -> {stats['tris_after']}, DFF {stats['dff_before_kb']} -> "
              f"{stats['dff_after_kb']} KB, TXD {stats['txd_before_kb']} -> {stats['txd_after_kb']} KB, {stats['checks']}", flush=True)
    (work / "jobs.json").write_text(json.dumps(all_jobs, indent=1))
    run_blender("blender_render.py", work / "jobs.json", timeout=3600)
    for name in names:
        contact_sheet(name, work / name / "render_before", work / name / "render_after", report[name],
                      preview / f"{name}.png")
    (out / "reporte.json").write_text(json.dumps(report, indent=1, ensure_ascii=False))
    print("DONE", flush=True)


if __name__ == "__main__":
    main()
