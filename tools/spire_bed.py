"""Black Marrow's invisible fallback surface for heightmap-based projectile passes.
The drawn and collidable terrain is the voxel field. The ordinary tunnel bed at
-1200 m would prematurely stop gunfire below the nursery in this deeper zone.
"""
from pathlib import Path
import struct
import zstandard

def bake(root):
    raw = struct.pack("<f", -3000.) * (1025 * 1025)
    enc = zstandard.ZstdCompressor(level=3)
    blocks = [enc.compress(raw[i:i+4096]) for i in range(0, len(raw), 4096)]
    header = struct.pack("<4sIII", b"GCPF", 2, 4096, len(raw))
    table = b"".join(struct.pack("<I", len(block)) for block in blocks)
    dest = root / "data/zones/hive_spire_h.bin"
    dest.parent.mkdir(parents=True,exist_ok=True)
    dest.write_bytes(header + table + b"".join(blocks) + b"GCPF")
    print(dest, dest.stat().st_size)

if __name__ == "__main__":
    bake(Path.cwd())
