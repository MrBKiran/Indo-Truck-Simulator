"""Reads a 1-arc-second SRTM tile (.hgt or .hgt.gz) and samples heights. Standard library only.

File format: 3601 x 3601 signed 16-bit big-endian integers, row 0 is the NORTH edge of the tile, column 0
the WEST edge, one sample per 1/3600 degree; -32768 marks a void. The tile name gives its south-west
corner, e.g. N13E076 covers lat 13..14, lon 76..77.

Elevations are radar surface heights (they include tree canopy and buildings), so the compiler smooths
them before using them as a road profile (design document section 12, "Terrain").
"""
import array
import gzip
import math
import sys

VOID = -32768


class Tile:
    def __init__(self, lat0: int, lon0: int, samples: array.array, size: int):
        self.lat0, self.lon0, self.size, self.s = lat0, lon0, size, samples
        self.n = size - 1                      # intervals per degree (3600 for 1 arc-second)

    @classmethod
    def load(cls, path: str, lat0: int, lon0: int):
        opener = gzip.open if str(path).endswith(".gz") else open
        with opener(path, "rb") as f:
            raw = f.read()
        count = len(raw) // 2
        size = int(math.isqrt(count))
        if size * size != count or size not in (1201, 3601):
            raise ValueError("not a square SRTM tile: %d samples" % count)
        a = array.array("h")
        a.frombytes(raw)
        if sys.byteorder == "little":
            a.byteswap()
        return cls(lat0, lon0, a, size)

    def raw(self, row: int, col: int) -> int:
        return self.s[row * self.size + col]

    def height(self, lat: float, lon: float) -> float:
        """Bilinear height in metres. Raises ValueError outside the tile or when any corner is a void."""
        r = (self.lat0 + 1 - lat) * self.n
        c = (lon - self.lon0) * self.n
        if not (0.0 <= r < self.n and 0.0 <= c < self.n):
            raise ValueError("(%.5f, %.5f) is outside tile N%dE%d" % (lat, lon, self.lat0, self.lon0))
        r0, c0 = int(r), int(c)
        fr, fc = r - r0, c - c0
        h00, h01 = self.raw(r0, c0), self.raw(r0, c0 + 1)
        h10, h11 = self.raw(r0 + 1, c0), self.raw(r0 + 1, c0 + 1)
        if VOID in (h00, h01, h10, h11):
            raise ValueError("void sample near (%.5f, %.5f)" % (lat, lon))
        top = h00 + (h01 - h00) * fc
        bot = h10 + (h11 - h10) * fc
        return top + (bot - top) * fr

    def count_voids(self, lat_min, lat_max, lon_min, lon_max) -> int:
        r0 = max(0, int((self.lat0 + 1 - lat_max) * self.n))
        r1 = min(self.n, int((self.lat0 + 1 - lat_min) * self.n) + 1)
        c0 = max(0, int((lon_min - self.lon0) * self.n))
        c1 = min(self.n, int((lon_max - self.lon0) * self.n) + 1)
        voids = 0
        for r in range(r0, r1 + 1):
            base = r * self.size
            voids += sum(1 for c in range(c0, c1 + 1) if self.s[base + c] == VOID)
        return voids
