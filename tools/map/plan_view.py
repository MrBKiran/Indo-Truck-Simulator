"""Draws a plan view (north up) of OpenStreetMap ways to a PNG, with no imaging library.

Use it to look at a junction before trusting numbers:
  python -I tools/map/plan_view.py <overpass.json> <lat> <lon> <half_size_m> <out.png> [metres_per_pixel]

Colours: NH48 carriageways red (one-way arrows), ramps orange, tertiary grey, other roads pale,
bridge ways have a dark outline, restaurants green dots, fuel orange squares. Grid lines every 500 m.
"""
import json
import math
import os
import struct
import sys
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # python -I does not add the script folder
import geo


class Canvas:
    def __init__(self, w, h, bg=(246, 244, 238)):
        self.w, self.h = w, h
        self.px = bytearray(bg * (w * h))

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            i = (y * self.w + x) * 3
            self.px[i:i + 3] = bytes(c)

    def disc(self, x, y, r, c):
        r2 = r * r
        for yy in range(int(y - r), int(y + r) + 1):
            for xx in range(int(x - r), int(x + r) + 1):
                if (xx - x) ** 2 + (yy - y) ** 2 <= r2:
                    self.set(xx, yy, c)

    def line(self, x0, y0, x1, y1, c, width=1.0):
        dx, dy = x1 - x0, y1 - y0
        r = max(width / 2.0, 0.5)
        steps = int(max(abs(dx), abs(dy)) / max(r * 0.6, 1.0)) + 1       # stamp spacing scales with the brush
        for i in range(steps + 1):
            t = i / steps
            self.disc(x0 + dx * t, y0 + dy * t, r, c)

    def rect(self, x, y, half, c):
        for yy in range(int(y - half), int(y + half) + 1):
            for xx in range(int(x - half), int(x + half) + 1):
                self.set(xx, yy, c)

    def save(self, path):
        raw = b"".join(b"\x00" + bytes(self.px[y * self.w * 3:(y + 1) * self.w * 3]) for y in range(self.h))

        def chunk(tag, data):
            body = tag + data
            return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

        png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", self.w, self.h, 8, 2, 0, 0, 0))
        png += chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
        with open(path, "wb") as f:
            f.write(png)


STYLE = {
    "trunk": ((200, 40, 40), 5.0), "trunk_link": ((230, 130, 30), 3.0), "primary": ((220, 150, 40), 4.0),
    "primary_link": ((230, 130, 30), 3.0), "secondary": ((215, 190, 60), 3.5), "secondary_link": ((215, 190, 60), 2.5),
    "tertiary": ((110, 110, 120), 3.0), "tertiary_link": ((110, 110, 120), 2.0), "unclassified": ((150, 150, 158), 2.0),
    "residential": ((190, 190, 196), 1.5), "service": ((170, 170, 180), 1.5), "track": ((196, 170, 130), 1.0),
}


def draw(doc, frame, cx, cz, half, mpp, out):
    size = int(2 * half / mpp)
    cv = Canvas(size, size)

    def to_px(lat, lon):
        x, z = frame.to_local(lat, lon)
        return (x - cx) / mpp + size / 2.0, (z - cz) / mpp + size / 2.0

    step = int(500 / mpp)
    for k in range(0, size, step):
        cv.line(k, 0, k, size, (228, 226, 220), 1)
        cv.line(0, k, size, k, (228, 226, 220), 1)
    ways = [e for e in doc["elements"] if e["type"] == "way" and "highway" in e.get("tags", {})]
    order = ["track", "residential", "service", "unclassified", "tertiary_link", "tertiary", "secondary_link", "secondary", "primary_link", "primary", "trunk_link", "trunk"]
    ways.sort(key=lambda w: order.index(w["tags"]["highway"]) if w["tags"]["highway"] in order else -1)
    for w in ways:
        t = w["tags"]
        col, wd = STYLE.get(t["highway"], ((200, 200, 200), 1.0))
        pts = [to_px(p["lat"], p["lon"]) for p in w["geometry"]]
        wd = max(1.0, wd / (mpp / 1.5))
        if t.get("bridge") in ("yes", "viaduct"):
            for a, b in zip(pts, pts[1:]):
                cv.line(a[0], a[1], b[0], b[1], (30, 30, 30), wd + 3)
        for a, b in zip(pts, pts[1:]):
            cv.line(a[0], a[1], b[0], b[1], col, wd)
        if t.get("oneway") == "yes" and t["highway"] in ("trunk", "trunk_link", "secondary", "tertiary"):
            acc = 0.0
            for a, b in zip(pts, pts[1:]):
                seg = math.hypot(b[0] - a[0], b[1] - a[1])
                acc += seg
                if acc > 150 / mpp and seg > 0:
                    acc = 0.0
                    ux, uy = (b[0] - a[0]) / seg, (b[1] - a[1]) / seg
                    cv.line(b[0], b[1], b[0] - ux * 9 - uy * 5, b[1] - uy * 9 + ux * 5, (255, 255, 255), 2)
                    cv.line(b[0], b[1], b[0] - ux * 9 + uy * 5, b[1] - uy * 9 - ux * 5, (255, 255, 255), 2)
    for e in doc["elements"]:
        t = e.get("tags", {})
        if e["type"] == "relation":
            continue
        lat = e.get("lat") or (e.get("geometry") or [{}])[0].get("lat")
        lon = e.get("lon") or (e.get("geometry") or [{}])[0].get("lon")
        if lat is None:
            continue
        x, y = to_px(lat, lon)
        if t.get("amenity") == "restaurant":
            cv.disc(x, y, 5, (30, 150, 60))
        elif t.get("amenity") == "fuel":
            cv.rect(x, y, 5, (240, 120, 20))
        elif t.get("place") in ("town", "city"):
            cv.disc(x, y, 7, (30, 60, 200))
    # scale bar 500 m and north arrow
    cv.line(20, size - 20, 20 + 500 / mpp, size - 20, (0, 0, 0), 3)
    cv.line(size - 30, 60, size - 30, 20, (0, 0, 0), 3)
    cv.line(size - 30, 20, size - 38, 32, (0, 0, 0), 3)
    cv.line(size - 30, 20, size - 22, 32, (0, 0, 0), 3)
    cv.save(out)
    return size


if __name__ == "__main__":
    src, lat, lon, half, out = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4]), sys.argv[5]
    mpp = float(sys.argv[6]) if len(sys.argv) > 6 else 2.0
    doc = json.load(open(src, encoding="utf-8"))
    frame = geo.LocalFrame.around(lat, lon)
    print("png size", draw(doc, frame, 0.0, 0.0, half, mpp, out))
