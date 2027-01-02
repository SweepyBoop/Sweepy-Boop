"""Generate SweepyBoop's original antialiased rounded-square texture."""
from pathlib import Path
from struct import pack


SIZE = 128
RADIUS = 19.0
PADDING = 0.5
SAMPLES = 8
HALF = SIZE / 2
FLAT = HALF - PADDING - RADIUS


def alpha(x, y):
    covered = 0
    for sy in range(SAMPLES):
        dy = max(abs(y + (sy + 0.5) / SAMPLES - HALF) - FLAT, 0)
        for sx in range(SAMPLES):
            dx = max(abs(x + (sx + 0.5) / SAMPLES - HALF) - FLAT, 0)
            covered += dx * dx + dy * dy <= RADIUS * RADIUS
    return round(255 * covered / (SAMPLES * SAMPLES))


def main():
    target = Path(__file__).resolve().parents[1] / "Art" / "ArenaBigAuraRounded.tga"
    header = pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 8)
    # Uncompressed BGRA, with white RGB for tinting and antialiased alpha for the mask.
    pixels = bytearray()
    for y in range(SIZE):
        for x in range(SIZE):
            pixels.extend((255, 255, 255, alpha(x, y)))
    target.write_bytes(header + pixels)


if __name__ == "__main__":
    main()
