"""Extract the HUD icon ("wzicon") of every custom weapon TXD in server/models as a PNG.

The WZ HUD (CEF) draws GTA's own icons from webviews/ui/public/weapons/<id>.png; a clan
variant that has its own icon (clan_weapons.txd_crc not NULL, texture "wzicon" in
models/<name>.txd, see prepare_weapon.py) gets <CRC32 of its TXD, 8 hex digits>.png in weapons/custom/ and the server
sends its CRC to the HUD (hud_cef.pwn).

Usage: python -I extract_custom_weapon_icons.py [models_dir] [out_dir]
"""
import sys
import zlib
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import rwskin as rw  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
models = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "models"
out = Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / "cef/webviews/ui/public/weapons/custom"
out.mkdir(parents=True, exist_ok=True)

for txd in sorted(models.glob("wpn_*.txd")):
    icon = [t for t in rw.read_txd(txd.read_bytes()) if t.name.lower() == "wzicon"]
    if not icon:
        print(f"{txd.stem}: no wzicon (keeps GTA's icon)")
        continue
    h, w = icon[0].rgba.shape[:2]
    crc = f"{zlib.crc32(txd.read_bytes()):08X}"
    Image.fromarray(icon[0].rgba, "RGBA").resize((128, 128), Image.LANCZOS).save(out / f"{crc}.png")
    print(f"{txd.stem}: {w}x{h} -> {crc}.png")
