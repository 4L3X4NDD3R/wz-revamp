"""Helpers for warzone.asi's custom vehicles.

Custom vehicles are <name>.dff / <name>.txd files (name: lowercase letters, digits
and _, at most 19 characters). The server registers them as artwork so 0.3.DL
downloads them on connect, and warzone.asi finds them in the 0.3.DL cache by CRC32
(custom_vehicles.dff_crc / txd_crc). 0.3.DL only accepts a .dff that is a valid
simple object ("Could not validate ... Error(44017)" for a car), so --pack wraps the
car: the served .dff is a tiny vanilla object (faketarget.dff, one atomic, no
texture) whose clump Extension carries the car's whole .dff in a chunk RenderWare
skips (WZ_PAYLOAD_CHUNK); the asi takes it out. models/wz_vehicles/ in the GTA
folder (plain files) still works as a local override. (An .img archive is not used: GTA's 8 archive slots are already
taken by GTA, SA-MP and 0.3.DL.)

Usage:
  python -I vehicle_files.py --check DIR
      validates every <name>.dff/<name>.txd pair in DIR (names, RenderWare headers)
  python -I vehicle_files.py --pack DIR OUT_DIR
      validates DIR and writes the files to serve (OUT_DIR = server/models): the
      wrapped .dff and the .txd, and prints the UPDATE with their CRCs
  python -I vehicle_files.py --extract GTA3.IMG MODEL NEWNAME OUT_DIR
      copies a vanilla model (e.g. sultan) out of gta3.img as NEWNAME.dff/.txd,
      handy to test the pipeline before having a real custom car
"""
import base64
import re
import struct
import sys
import zlib
from pathlib import Path

SECTOR = 2048
# Unregistered RenderWare plugin id: RW and GTA skip it when reading the clump.
WZ_PAYLOAD_CHUNK = 0x00575A01
RW_EXTENSION = 0x03
# gta3.img faketarget.dff (522 bytes): one atomic, no texture, clump Extension empty.
CARRIER_DFF = base64.b64decode(
    "EAAAAP4BAAD//wMYAQAAAAwAAAD//wMYAQAAAAAAAAAAAAAADgAAAGoAAAD//wMYAQAAADwAAAD/"
    "/wMYAQAAAAAAgD8AAAAAAAAAAAAAAAAAAIA/AAAAAAAAAAAAAAAAAACAPwAAAAAAAAAAAAAAAP//"
    "//8AAAAAAwAAABYAAAD//wMY/vJTAgoAAAD//wMYZmFrZXRhcmdldBoAAAAkAQAA//8DGAEAAAAE"
    "AAAA//8DGAEAAAAPAAAACAEAAP//AxgBAAAAVAAAAP//AxhjAAAAAQAAAAMAAAABAAAAAQAAAAAA"
    "AgDn9GY9DvdCvRzIMcArSjA9AQAAAAAAAABuRQE9LY+6vF4xMMBwRQE9RFOUvdpeM8AwUqY9KI+6"
    "vNpeM8AIAAAAVAAAAP//AxgBAAAACAAAAP//AxgBAAAA/////wcAAAA0AAAA//8DGAEAAAAcAAAA"
    "//8DGAAAAACvbmj//DIvAAAAAAAAAIA/AAAAAAAAgD8DAAAAAAAAAP//AxgDAAAAPAAAAP//AxgO"
    "BQAAIAAAAP//AxgBAAAAAQAAAAMAAAADAAAAAAAAAAAAAAABAAAAAgAAAP3yUwIEAAAA//8DGAAA"
    "AAAUAAAAKAAAAP//AxgBAAAAEAAAAP//AxgAAAAAAAAAAAUAAAAAAAAAAwAAAAAAAAD//wMYAwAA"
    "AAAAAAD//wMY"
)
NAME_RE = re.compile(r"^[a-z0-9_]{1,19}$")
RW_CLUMP, RW_TEXDICTIONARY = 0x10, 0x16


def read_img(path: Path):
    data = path.read_bytes()
    if data[:4] != b"VER2":
        raise SystemExit(f"{path} is not an IMG VER2 archive")
    count = struct.unpack_from("<I", data, 4)[0]
    out = {}
    for i in range(count):
        off, size, size2 = struct.unpack_from("<IHH", data, 8 + i * 32)
        name = data[8 + i * 32 + 8:8 + i * 32 + 32].split(b"\0")[0].decode("latin1").lower()
        size = size or size2
        out[name] = data[off * SECTOR:(off + size) * SECTOR]
    return out


def extract(img: Path, model: str, new_name: str, out_dir: Path):
    files = read_img(img)
    out_dir.mkdir(parents=True, exist_ok=True)
    for ext in ("dff", "txd"):
        blob = files.get(f"{model.lower()}.{ext}")
        if blob is None:
            raise SystemExit(f"{model}.{ext} not found in {img}")
        (out_dir / f"{new_name}.{ext}").write_bytes(blob)
        print(f"extracted {model}.{ext} -> {new_name}.{ext} ({len(blob)} bytes)")


def rw_ok(path: Path, chunk: int) -> bool:
    data = path.read_bytes()
    if len(data) < 12:
        return False
    cid, size = struct.unpack_from("<II", data, 0)
    return cid == chunk and 12 + size <= len(data)


def check(src: Path):
    pairs = 0
    ok = []
    for dff in sorted(src.glob("*.dff")):
        name = dff.stem.lower()
        txd = dff.with_suffix(".txd")
        problems = []
        if not NAME_RE.match(name):
            problems.append("bad name (a-z, 0-9, _, max 19)")
        if not txd.exists():
            problems.append("no .txd")
        elif not rw_ok(txd, RW_TEXDICTIONARY):
            problems.append(".txd is not a RenderWare texture dictionary")
        if not rw_ok(dff, RW_CLUMP):
            problems.append(".dff is not a RenderWare clump")
        print(f"{name}: {'OK' if not problems else '; '.join(problems)}")
        if not problems:
            ok.append((name, dff, txd))
        pairs += 1
    if pairs == 0:
        raise SystemExit(f"no .dff files in {src}")
    return ok


def wrap_dff(car: bytes) -> bytes:
    """Carrier clump with `car` inside its (last, top-level) Extension chunk."""
    c = bytearray(CARRIER_DFF)
    cid, csize, ver = struct.unpack_from("<III", c, 0)
    ext_off = 12 + csize - 12  # the clump's own Extension is its last child
    eid, esize, _ = struct.unpack_from("<III", c, ext_off)
    assert cid == RW_CLUMP and eid == RW_EXTENSION and esize == 0 and ext_off + 12 == len(c)
    payload = struct.pack("<III", WZ_PAYLOAD_CHUNK, len(car), ver) + car
    struct.pack_into("<I", c, 4, csize + len(payload))
    struct.pack_into("<I", c, ext_off + 4, len(payload))
    return bytes(c) + payload


def pack(src: Path, out: Path):
    out.mkdir(parents=True, exist_ok=True)
    for name, dff, txd in check(src):
        car = dff.read_bytes()
        car = car[:12 + struct.unpack_from("<I", car, 4)[0]]  # drop sector padding
        wrapped = wrap_dff(car)
        tdata = txd.read_bytes()
        (out / f"{name}.dff").write_bytes(wrapped)
        (out / f"{name}.txd").write_bytes(tdata)
        dcrc, tcrc = "0x%X" % zlib.crc32(wrapped), "0x%X" % zlib.crc32(tdata)
        print(f"  -> {out / name}.dff ({len(wrapped)} bytes) / .txd")
        print(f"  UPDATE custom_vehicles SET dff_crc = '{dcrc}', txd_crc = '{tcrc}' WHERE name = '{name}';")


if __name__ == "__main__":
    if len(sys.argv) == 6 and sys.argv[1] == "--extract":
        extract(Path(sys.argv[2]), sys.argv[3], sys.argv[4], Path(sys.argv[5]))
    elif len(sys.argv) == 3 and sys.argv[1] == "--check":
        check(Path(sys.argv[2]))
    elif len(sys.argv) == 4 and sys.argv[1] == "--pack":
        pack(Path(sys.argv[2]), Path(sys.argv[3]))
    else:
        raise SystemExit(__doc__)
