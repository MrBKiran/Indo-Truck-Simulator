"""Plan-view PNG of a COMPILED corridor (map.json), for reviewing what the game will actually load.

    python -I tools/map/preview.py map/nh48_sira/map.json <out.png> [centre_x centre_z half_m m_per_px]

With no window arguments it draws the whole map. Game coordinates: x east, z south (north is up in the picture).
Colours: carriageways dark, bridges orange, side roads grey, access/turn-around blue, median green line,
buildings brown, facility bays purple, trees dots, signs yellow, closures red.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from plan_view import Canvas  # noqa: E402

KIND = {"carriageway": (40, 44, 52), "road": (120, 124, 130), "service": (150, 150, 150), "link": (95, 100, 108),
        "access": (45, 110, 190), "turnaround": (45, 110, 190)}


def render(m, out, cx=None, cz=None, half=None, mpp=2.0):
    t = m["terrain"]
    x0, x1 = t["x0"], t["x0"] + (t["nx"] - 1) * t["step"]
    z0, z1 = t["z0"], t["z0"] + (t["nz"] - 1) * t["step"]
    if cx is None:
        cx, cz = (x0 + x1) / 2.0, (z0 + z1) / 2.0
        w, h = x1 - x0, z1 - z0
    else:
        w = h = 2.0 * half
    W, H = int(w / mpp), int(h / mpp)
    cv = Canvas(W, H)

    def px(x, z):
        return ((x - (cx - w / 2.0)) / mpp, (z - (cz - h / 2.0)) / mpp)
    hs = t["h_cm"]
    lo, hi = min(hs), max(hs)
    for j in range(0, H):
        for i in range(0, W):
            gx = (cx - w / 2.0 + i * mpp - x0) / t["step"]
            gz = (cz - h / 2.0 + j * mpp - z0) / t["step"]
            gi, gj = min(max(int(gx), 0), t["nx"] - 1), min(max(int(gz), 0), t["nz"] - 1)
            v = (hs[gj * t["nx"] + gi] - lo) / max(hi - lo, 1)
            cv.set(i, j, (int(212 - 40 * v), int(226 - 30 * v), int(196 - 50 * v)))
    for tr in m["trees"]:
        a, b = px(tr[0], tr[2])
        cv.disc(a, b, max(1.0, 3.5 / mpp), (86, 140, 80))
    for e in m["edges"]:
        col = KIND[e["kind"]]
        wid = max(1.0, (e["wl"] + e["wr"]) / mpp)
        p = e["pts"]
        for i in range(0, len(p) - 3, 3):
            a, b = px(p[i], p[i + 2])
            c, d = px(p[i + 3], p[i + 5])
            br = any(r[0] <= (i // 3) * 5.0 <= r[1] for r in e["bridges"])
            cv.line(a, b, c, d, (230, 140, 30) if br else col, wid)
    mp = m["median"]["pts"]
    for i in range(0, len(mp) - 3, 3):
        a, b = px(mp[i], mp[i + 2])
        c, d = px(mp[i + 3], mp[i + 5])
        cv.line(a, b, c, d, (70, 160, 90), max(1.0, 0.6 / mpp))
    for b in m["buildings"]:
        a, c = px(b["centre"][0], b["centre"][1])
        cv.rect(a, c, max(2.0, b["half"][0] / mpp), (150, 100, 70))
    f = m["facility"]
    for bay in f["bays"]:
        pts = bay["poly"]
        for k in range(4):
            a, c = px(pts[k][0], pts[k][1])
            d, e2 = px(pts[(k + 1) % 4][0], pts[(k + 1) % 4][1])
            cv.line(a, c, d, e2, (140, 60, 170), 1.0)
    for s in m["signs"]:
        a, c = px(s["pos"][0], s["pos"][2])
        cv.disc(a, c, max(2.0, 2.5 / mpp), (240, 200, 20))
    for c0 in m["closures"]:
        a, c = px(c0["pos"][0], c0["pos"][2])
        cv.disc(a, c, max(2.5, 4.0 / mpp), (210, 40, 40))
    cv.save(out)


if __name__ == "__main__":
    with open(sys.argv[1], "r", encoding="utf-8") as fh:
        doc = json.load(fh)
    if len(sys.argv) > 3:
        render(doc, sys.argv[2], float(sys.argv[3]), float(sys.argv[4]), float(sys.argv[5]), float(sys.argv[6]))
    else:
        render(doc, sys.argv[2])
