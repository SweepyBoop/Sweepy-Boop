"""Generate SweepyBoop's original antialiased rounded-square texture."""
from math import hypot
from pathlib import Path
from struct import pack


SIZE = 128
# Measure the edge in base icon units, not texture texels. A roughly one-unit
# feather stays visible when the client downsamples to the small arena icon.
BASE_SIZE = 36.0
RADIUS = 5.4
INSET = 0.58
FEATHER = 1.12
HALF = BASE_SIZE / 2
FLAT = HALF - INSET - RADIUS


def alpha(x, y):
    dx = abs((x + 0.5) * BASE_SIZE / SIZE - HALF) - FLAT
    dy = abs((y + 0.5) * BASE_SIZE / SIZE - HALF) - FLAT
    distance = hypot(max(dx, 0), max(dy, 0)) + min(max(dx, dy), 0) - RADIUS
    coverage = max(0, min(1, 0.5 - distance / FEATHER))
    return round(255 * coverage * coverage * (3 - 2 * coverage))


def main():
    target = Path(__file__).resolve().parents[1] / "Art" / "ArenaBigAuraRounded.tga"
    header = pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 8)
    # Uncompressed BGRA, with white RGB for tinting and a feathered alpha mask.
    pixels = bytearray()
    for y in range(SIZE):
        for x in range(SIZE):
            pixels.extend((255, 255, 255, alpha(x, y)))
    target.write_bytes(header + pixels)


if __name__ == "__main__":
    main()
