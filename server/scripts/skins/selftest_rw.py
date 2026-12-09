"""Round-trip checks for rwskin: chunk tree, geometry rewrite and DXT codec."""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
import rwskin  # noqa: E402


def main(folder: str) -> int:
    ok = True
    for dff_path in sorted(Path(folder).glob("*.dff")):
        data = dff_path.read_bytes()
        tree_same = rwskin.load_tree(data).serialize() == data
        d = rwskin.read_dff(data)
        rewritten = rwskin.write_dff(rwskin.read_dff(data), d.geo)
        d2 = rwskin.read_dff(rewritten)
        geo_same = (np.array_equal(d.geo.positions, d2.geo.positions) and np.array_equal(d.geo.faces, d2.geo.faces)
                    and np.array_equal(d.geo.face_mat, d2.geo.face_mat) and np.array_equal(d.geo.uvs, d2.geo.uvs)
                    and np.array_equal(d.geo.skin.indices, d2.geo.skin.indices)
                    and np.array_equal(d.geo.skin.weights, d2.geo.skin.weights))
        byte_same = rewritten == data
        bounds = d.geo.positions.min(0).round(2), d.geo.positions.max(0).round(2)
        print(f"{dff_path.stem:8} tree={tree_same} geometry={geo_same} bytes={byte_same} bounds={bounds}")
        ok &= tree_same and geo_same

        txd = dff_path.with_suffix(".txd").read_bytes()
        texs = rwskin.read_txd(txd)
        t = texs[0]
        small = np.asarray(__import__("PIL.Image", fromlist=["Image"]).fromarray(t.rgba).resize((64, 64)))
        enc = rwskin.encode_dxt(small, "DXT1")
        dec = rwskin.decode_dxt(enc, 64, 64, "DXT1")
        err = np.abs(dec[..., :3].astype(int) - small[..., :3].astype(int)).mean()
        print(f"         txd textures={len(texs)} dxt1 roundtrip mean err={err:.2f}")
        ok &= err < 12
    print("ALL OK" if ok else "FAILED")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
