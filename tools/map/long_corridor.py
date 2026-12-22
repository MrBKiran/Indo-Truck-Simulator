"""Extra stages for long corridors (config key "long": true). Standard library only.

The 3.65 km pilot stores one solid rectangle of land. A 30 km road that runs diagonally would need a rectangle that is
almost all empty, so a long corridor keeps land only in the 250 m cells near a road and writes it as a compact binary
file (land.bin, gzip) next to map.json:

    for every cell, in the order of map.json land.cells: 25 x 25 heights (float32, metres), row 0 northernmost
    then every tree, cell by cell in the same order: x, y, z, scale, variant (float32 each)

It also lines village and town streets with houses and shops, and puts up exit, town and distance signs. Place names,
road geometry and distances come from OpenStreetMap; every building, its position and its look is invented.
"""
import array
import gzip
import math
import random
import struct

import alignment as al
import terrain

SIDE = 25                       # height samples per cell side (cell_m / grid_m)
PLACES = {"town": 1500.0, "suburb": 800.0, "village": 340.0, "hamlet": 220.0}       # how far houses line the streets, m


# ------------------------------------------------------------------ which land is kept
def cells_near(edges, cell_m, ring):
    """Game cells (cx east, cz south) that hold a road, plus `ring` cells all round."""
    own = set()
    for e in edges:
        for p in e["pts"]:
            own.add((int(math.floor(p[0] / cell_m)), int(math.floor(-p[1] / cell_m))))
    out = set()
    for cx, cz in own:
        for i in range(-ring, ring + 1):
            for j in range(-ring, ring + 1):
                out.add((cx + i, cz + j))
    return out


def build_base(bounds, step, cell_m, cells, frame, tile):
    """Like terrain.build_base, but reads the elevation model only in the kept cells and one cell round them."""
    e0, n0, e1, n1 = bounds
    nx, ny = int(round((e1 - e0) / step)) + 1, int(round((n1 - n0) / step)) + 1
    g = terrain.Grid(e0, n0, step, 2, 2)
    g.nx, g.ny, g.h = nx, ny, array.array("d", bytes(8 * nx * ny))          # millions of heights: far smaller than a list
    wide = {(cx + i, cz + j) for cx, cz in cells for i in (-1, 0, 1) for j in (-1, 0, 1)}
    per = int(round(cell_m / step))
    for cx, cz in sorted(wide):
        west, south = cx * cell_m, -(cz + 1) * cell_m
        # latitude and longitude are linear across 250 m to well under a millimetre, so only the corners are projected
        la0, lo0 = frame.to_wgs84(west, -south)
        la1, lo1 = frame.to_wgs84(west + cell_m, -south)
        la2, lo2 = frame.to_wgs84(west, -(south + cell_m))
        i0, j0 = int(round((west - e0) / step)), int(round((south - n0) / step))
        # the same bilinear sampling as dem.Tile.height, with the cell's rows and columns worked out once
        r00, c00 = (tile.lat0 + 1 - la0) * tile.n, (lo0 - tile.lon0) * tile.n
        rdu, cdu = -(la1 - la0) * tile.n / per, (lo1 - lo0) * tile.n / per
        rdv, cdv = -(la2 - la0) * tile.n / per, (lo2 - lo0) * tile.n / per
        for r, c in ((r00, c00), (r00 + rdu * per, c00 + cdu * per), (r00 + rdv * per, c00 + cdv * per), (r00 + (rdu + rdv) * per, c00 + (cdu + cdv) * per)):
            if not (0.0 <= r < tile.n - 1 and 0.0 <= c < tile.n - 1):
                raise ValueError("cell %d, %d reaches outside the elevation tile" % (cx, cz))
        s, size = tile.s, tile.size
        for j in range(per + 1):
            if not 0 <= j0 + j < ny:
                continue
            r1, c1, at = r00 + rdv * j, c00 + cdv * j, (j0 + j) * nx + i0
            for i in range(per + 1):
                if 0 <= i0 + i < nx:
                    r, c = r1 + rdu * i, c1 + cdu * i
                    ri, ci = int(r), int(c)
                    fr, fc, k = r - ri, c - ci, ri * size + ci
                    h00, h01, h10, h11 = s[k], s[k + 1], s[k + size], s[k + size + 1]
                    if min(h00, h01, h10, h11) == -32768:
                        raise ValueError("void sample in cell %d, %d" % (cx, cz))
                    top = h00 + (h01 - h00) * fc
                    g.h[at + i] = top + (h10 + (h11 - h10) * fc - top) * fr
    # Same smoothing as the pilot, done one row of cells at a time over the stretch of cells it holds. The blur reaches
    # 6 vertices, so the spare cell all round keeps the cut edges out of the kept land.
    raw, out = g.h, g.h[:]
    rows = {}
    for cx, cz in cells:
        rows.setdefault(cz, []).append(cx)
    for cz, xs in rows.items():
        xs.sort()
        runs, start = [], xs[0]
        for a, b in zip(xs, xs[1:] + [None]):
            if b != a + 1:
                runs.append((start, a))
                start = b
        j0 = int(round((-(cz + 1) * cell_m - n0) / step))
        ja, jb = max(j0 - 7, 0), min(j0 + per + 7, ny - 1)
        for c0, c1 in runs:
            i0, i1 = int(round((c0 * cell_m - e0) / step)), int(round(((c1 + 1) * cell_m - e0) / step))
            ia, ib = max(i0 - 7, 0), min(i1 + 7, nx - 1)
            w = ib - ia + 1
            part = []
            for j in range(ja, jb + 1):
                part += raw[j * nx + ia:j * nx + ib + 1]
            part = terrain.box_blur(part, w, jb - ja + 1, 3, 2)
            for j in range(max(j0, 0), min(j0 + per, ny - 1) + 1):
                k = (j - ja) * w
                out[j * nx + i0:j * nx + i1 + 1] = array.array("d", part[k + i0 - ia:k + i1 - ia + 1])
    g.h = out
    return g


def near_mask(grid, roads, pads):
    """Grid vertices a road platform or a facility pad can reach. Everywhere else the land is the elevation model."""
    keep = bytearray(grid.nx * grid.ny)

    def mark(x0, y0, x1, y1):
        i0, i1 = max(int((x0 - grid.x0) / grid.step), 0), min(int((x1 - grid.x0) / grid.step) + 1, grid.nx - 1)
        for j in range(max(int((y0 - grid.y0) / grid.step), 0), min(int((y1 - grid.y0) / grid.step) + 1, grid.ny - 1) + 1):
            if i1 >= i0:
                keep[j * grid.nx + i0:j * grid.nx + i1 + 1] = b"\x01" * (i1 - i0 + 1)
    for r in roads:
        reach = max(r["wl"], r["wr"]) + terrain.BLEND_M + 1.0
        for a, b in zip(r["pts"], r["pts"][1:]):
            mark(min(a[0], b[0]) - reach, min(a[1], b[1]) - reach, max(a[0], b[0]) + reach, max(a[1], b[1]) + reach)
    for pad in pads:
        xs, ys = [q[0] for q in pad["poly"]], [q[1] for q in pad["poly"]]
        reach = terrain.BLEND_M + 1.0
        mark(min(xs) - reach, min(ys) - reach, max(xs) + reach, max(ys) + reach)
    return keep


# ------------------------------------------------------------------ network clean-up
def contract_short(net, limit=6.0):
    """Removes side-road stubs shorter than `limit` by joining their two ends. Returns notes."""
    notes = []
    on_main = {n for e in net.edges if e["kind"] == "carriageway" for n in (e["from"], e["to"])}
    again = True
    while again:
        again = False
        for e in net.edges:
            if e["kind"] == "carriageway" or al.length(e["pts"]) >= limit:
                continue
            a, b = e["from"], e["to"]
            if a in on_main and b in on_main:
                continue
            keep, drop = (b, a) if b in on_main else (a, b)
            net.edges.remove(e)
            if keep != drop:
                p = net.nodes[keep]["en"]
                for o in net.edges:
                    for end, at in (("from", 0), ("to", -1)):
                        if o[end] == drop:
                            o[end] = keep
                            o["pts"] = _pull(o["pts"], at, p)
                net.nodes.pop(drop, None)
            notes.append("joined the ends of %s (%.1f m stub)" % (e["id"], al.length(e["pts"])))
            again = True
            break
    net.edges[:] = [e for e in net.edges if not (e["from"] == e["to"] and al.length(e["pts"]) < 30.0)]
    used = {n for e in net.edges for n in (e["from"], e["to"])}
    for n in [n for n in net.nodes if n not in used]:
        net.nodes.pop(n)
    net.orphans[:] = []
    degree = {}
    for e in net.edges:
        for n in (e["from"], e["to"]):
            degree[n] = degree.get(n, 0) + 1
    for n, d in degree.items():
        if d == 1 and n not in ("nb_in", "nb_out", "sb_in", "sb_out"):
            e = [x for x in net.edges if n in (x["from"], x["to"])][0]
            net.orphans.append({"node": n, "edge": e["id"], "why": "cut by the corridor boundary or buffer"})
    return notes


def _pull(pts, at, p, blend=30.0):
    """Moves one end of a line onto p and eases the shift out over `blend` metres."""
    d = (p[0] - pts[at][0], p[1] - pts[at][1])
    cum = al.cumulative(pts)
    out = []
    for q, c in zip(pts, cum):
        w = max(0.0, 1.0 - (c if at == 0 else cum[-1] - c) / blend)
        w = w * w * (3.0 - 2.0 * w)
        out.append((q[0] + d[0] * w, q[1] + d[1] * w))
    out[at] = p
    return out


# ------------------------------------------------------------------ side-road heights
SIDE_GRADE = 0.0775             # steepest a side road or ramp is ever made; the acceptance limit is 8 %


def ease_nodes(net, nh, caps):
    """Junction heights (nh, changed in place) such that no side road has to be steeper than SIDE_GRADE between its ends.
    Junctions on NH 48 stay where they are. caps: {edge id: [(station, highest surface allowed), ...]} under bridges."""
    fixed = {n for e in net.edges if e["kind"] == "carriageway" for n in (e["from"], e["to"])} | {n for n in net.nodes if n.startswith("F1_")}
    rows = [(e["from"], e["to"], al.length(e["pts"]) * SIDE_GRADE * 0.995, e["id"]) for e in net.edges if e["kind"] != "carriageway"]
    lens = {e["id"]: al.length(e["pts"]) for e in net.edges}
    for _ in range(400):
        worst = 0.0
        for a, b, room, eid in rows:
            for st, top in caps.get(eid, ()):
                for n, d in ((a, st), (b, lens[eid] - st)):
                    limit = top + d * SIDE_GRADE * 0.995
                    if n not in fixed and nh[n] > limit:
                        worst = max(worst, nh[n] - limit)
                        nh[n] = limit
            over = abs(nh[a] - nh[b]) - room
            if over <= 0.001 or (a in fixed and b in fixed):
                continue
            worst = max(worst, over)
            sign = 1.0 if nh[a] > nh[b] else -1.0
            share = 0.0 if a in fixed else (1.0 if b in fixed else 0.5)
            nh[a] -= sign * over * share
            nh[b] += sign * over * (1.0 - share)
        if worst < 0.005:
            break


def ease_profile(pts, h, caps):
    """Keeps a side road's two end heights and limits its slope in between (and its height under a bridge)."""
    cum = al.cumulative(pts)
    total = cum[-1]
    g = max(SIDE_GRADE, abs(h[-1] - h[0]) / max(total, 0.1))
    out = []
    for c, v in zip(cum, h):
        top = min([h[0] + g * c, h[-1] + g * (total - c)] + [t + g * abs(c - s) for s, t in caps])
        out.append(max(min(v, top), h[0] - g * c, h[-1] - g * (total - c)))
    for order in (range(1, len(out)), range(len(out) - 2, -1, -1)):
        for i in order:
            j = i - 1 if order.step > 0 else i + 1
            d = g * abs(cum[i] - cum[j])
            out[i] = min(max(out[i], out[j] - d), out[j] + d)
    out[0], out[-1] = h[0], h[-1]
    return out


# ------------------------------------------------------------------ places
def places(doc, frame):
    out = []
    for el in doc["elements"]:
        t = el.get("tags", {})
        if el["type"] == "node" and t.get("place") in PLACES:
            x, z = frame.to_local(el["lat"], el["lon"])
            out.append({"id": el["id"], "en": (x, -z), "kind": t["place"], "name": t.get("name", "") if t.get("name", "").isascii() else t.get("name:en", ""),
                        "kn": t.get("name:kn", "") or (t.get("name", "") if not t.get("name", "").isascii() else "")})
    for p in out:
        if not p["name"]:
            p["name"] = next((el["tags"].get("name:en", "") for el in doc["elements"] if el["id"] == p["id"] and el["type"] == "node"), "")
    return sorted(out, key=lambda p: p["id"])


def settle(net, spots, final, roads, pads, seed, limit_per_cell=9, cell_m=250.0):
    """Rows of invented houses and shops along the streets of mapped places. Deterministic."""
    rng = random.Random(seed)
    idx = terrain.index_roads(roads, 24.0)
    placed, bins, per_cell = [], {}, {}
    for e in sorted((e for e in net.edges if e["kind"] in ("road", "service", "street") and not e.get("authored")), key=lambda e: e["id"]):
        cum = al.cumulative(e["pts"])
        xs, ys = [p[0] for p in e["pts"]], [p[1] for p in e["pts"]]
        west, east, south, north = min(xs), max(xs), min(ys), max(ys)
        near = [s for s in spots if west - PLACES[s["kind"]] < s["en"][0] < east + PLACES[s["kind"]]
                and south - PLACES[s["kind"]] < s["en"][1] < north + PLACES[s["kind"]]
                and al.nearest(e["pts"], s["en"], cum)[0] < PLACES[s["kind"]]]
        if not near:
            continue
        for side in (1.0, -1.0):
            s = 16.0
            while s < cum[-1] - 16.0:
                p, t = al.point_at(e["pts"], cum, s)
                best = min(near, key=lambda q: al.dist(p, q["en"]) / PLACES[q["kind"]])
                f = al.dist(p, best["en"]) / PLACES[best["kind"]]
                town = best["kind"] in ("town", "suburb")
                roll, wide = rng.random(), rng.random()
                hx = 3.2 + 3.6 * wide if town else 2.8 + 2.4 * wide
                hz = rng.uniform(3.0, 4.6)
                gap = rng.uniform(0.6, 4.0) if town else rng.uniform(3.0, 16.0)
                kind = "shop" if rng.random() < (0.62 if town else 0.25) else "house"
                floors = 1 + (1 if rng.random() < (0.45 if town else 0.10) else 0) + (1 if town and rng.random() < 0.12 else 0)
                tint = rng.randrange(8)
                step = 2.0 * hx + gap
                s += step
                if f > 1.0 or roll > 0.94 - 0.55 * f * f:
                    continue
                ln = al.left_normal(t)
                off = (e["wl"] if side > 0 else e["wr"]) + rng.uniform(3.2, 5.0) + hz
                c = (p[0] + ln[0] * off * side, p[1] + ln[1] * off * side)
                r = math.hypot(hx, hz)
                if any(d < max(roads[ei]["wl"], roads[ei]["wr"]) + (hz if roads[ei]["pts"] is e["pts"] else r) + 1.5 for (ei, si), d, tt, q in idx.near(c, r + 16.0)):
                    continue
                if any(terrain.poly_distance(c, pad["poly"]) < r + 6.0 for pad in pads):
                    continue
                b = (int(c[0] // 20.0), int(c[1] // 20.0))
                if any(al.dist(c, o) < r + ro + 0.4 and not _apart(c, t, hx, hz, o, to, ho)
                       for i in range(b[0] - 1, b[0] + 2) for j in range(b[1] - 1, b[1] + 2) for o, ro, to, ho in bins.get((i, j), ())):
                    continue
                cell = (int(math.floor(c[0] / cell_m)), int(math.floor(-c[1] / cell_m)))
                if per_cell.get(cell, 0) >= (limit_per_cell * 4 if town else limit_per_cell):
                    continue
                lo = min(final.at(c[0] + dx, c[1] + dy) for dx in (-hx, hx) for dy in (-hx, hx))
                hi = max(final.at(c[0] + dx, c[1] + dy) for dx in (-hx, hx) for dy in (-hx, hx))
                if hi - lo > 2.0:
                    continue
                per_cell[cell] = per_cell.get(cell, 0) + 1
                bins.setdefault(b, []).append((c, r, t, (hx, hz)))
                yaw = math.atan2(t[1], t[0]) if side > 0 else math.atan2(-t[1], -t[0])       # the front looks at the street
                placed.append({"id": "s%d" % len(placed), "kind": kind, "centre": [round(c[0], 2), round(-c[1], 2)], "half": [round(hx, 2), round(hz, 2)],
                               "yaw_en": round(yaw, 3), "base": round(lo, 2), "height": round(3.3 * floors, 1), "floors": floors, "tint": tint, "source": "invented"})
    return placed


def _apart(c, t, hx, hz, o, to, ho):
    """Separating-axis test of two house footprints with 0.4 m between them."""
    d = (o[0] - c[0], o[1] - c[1])
    for ax in (t, al.left_normal(t), to, al.left_normal(to)):
        ra = hx * abs(ax[0] * t[0] + ax[1] * t[1]) + hz * abs(-ax[0] * t[1] + ax[1] * t[0])
        rb = ho[0] * abs(ax[0] * to[0] + ax[1] * to[1]) + ho[1] * abs(-ax[0] * to[1] + ax[1] * to[0])
        if abs(d[0] * ax[0] + d[1] * ax[1]) > ra + rb + 0.4:
            return True
    return False


def place_trees(seed, cells, cell_m, grid, roads, pads, houses, spacing):
    """Trees on a jittered grid, cell by cell. Returns {cell: [[E, height, N, scale, variant], ...]}."""
    idx = terrain.index_roads(roads, 24.0)
    by = {}
    for h in houses:
        c = (h["centre"][0], -h["centre"][1])
        by.setdefault((int(c[0] // 40.0), int(c[1] // 40.0)), []).append((c, max(h["half"]) + 2.5))
    out = {}
    n = int(cell_m // spacing)
    d = cell_m / n
    for cx, cz in sorted(cells):
        rng = random.Random("%d/%d/%d" % (seed, cx, cz))
        rows = []
        for i in range(n):
            for j in range(n):
                p = (cx * cell_m + (i + 0.5 + rng.uniform(-0.45, 0.45)) * d, -(cz + 1) * cell_m + (j + 0.5 + rng.uniform(-0.45, 0.45)) * d)
                keep, scale, kind = rng.random(), rng.uniform(0.8, 1.45), rng.randrange(3)
                patch = math.sin(p[0] * 0.011 + 1.3) * math.sin(p[1] * 0.0093 + 0.4)
                if keep > 0.78 + 0.32 * patch:
                    continue
                if any(dd < max(roads[ei]["wl"], roads[ei]["wr"]) + 7.0 for (ei, si), dd, t, q in idx.near(p, 24.0)):
                    continue
                if any(terrain.poly_distance(p, pad["poly"]) < 10.0 for pad in pads if al.dist(p, pad["poly"][0]) < 200.0):
                    continue
                b = (int(p[0] // 40.0), int(p[1] // 40.0))
                if any(al.dist(p, c) < r for u in (-1, 0, 1) for v in (-1, 0, 1) for c, r in by.get((b[0] + u, b[1] + v), ())):
                    continue
                rows.append([round(p[0], 1), round(grid.at(p[0], p[1]), 2), round(p[1], 1), round(scale, 2), kind])
        out[(cx, cz)] = rows
    return out


# ------------------------------------------------------------------ signs
def road_signs(net, cfg, spots, chain_point, prof_at):
    """Exit boards, distance boards and village name boards. Names and distances come from the map data, the signs do not."""
    total = net.mid_cum[-1]
    left = 7.75 + 1.6
    signs = []

    def add(sid, chain, st, lines, w, h, kind="board", post=2.6, lat=left):
        if not 30.0 < st < total - 30.0:
            return
        p, t = chain_point(net, chain, st, lat)
        y = prof_at(st)
        signs.append({"id": sid, "kind": kind, "pos": [round(p[0], 2), round(y + post, 2), round(-p[1], 2)], "base_y": round(y, 2),
                      "face": [round(-t[0], 2), round(t[1], 2)], "lines": lines, "w": w, "h": h, "post_h": post})
    dirs = (("nb", 1.0), ("sb", -1.0))
    where = {a["osm"]: a for a in net.attach}
    exits = {"nb": [], "sb": []}
    for e in net.edges:
        if e["kind"] in ("link", "road") and e["from"].startswith("n") and e["from"][1:].isdigit() and int(e["from"][1:]) in where:
            a = where[int(e["from"][1:])]
            end = e["pts"][-1]
            near = [s for s in spots if s["name"] and al.dist(s["en"], end) < (3500.0 if s["kind"] == "town" else 1500.0)]
            if not near:
                continue
            best = min(near, key=lambda s: al.dist(s["en"], end) * {"town": 0.35, "suburb": 1.2}.get(s["kind"], 1.0))
            exits[a["chain"]].append((a["station"], best))
    for chain, d in dirs:
        last = None
        for st, s in sorted(exits[chain], key=lambda x: x[0] * d):
            if last is not None and abs(st - last) < 700.0:
                continue
            last = st
            for back in (500.0, 120.0):
                add("x_%s_%d_%d" % (chain, st, back), chain, st - d * back, ["EXIT  %d m" % back, s["name"].upper()] + ([s["kn"]] if s["kn"] else []), 3.4, 1.9)
        marks = []
        for name in cfg.get("landmarks", []):
            s = next(q for q in spots if q["name"] == name)
            marks.append((al.nearest(net.mid, s["en"], net.mid_cum)[1], s))
        k = 0
        for st in [1200.0 + 3000.0 * i for i in range(int(total // 3000.0) + 1)]:
            at = st if d > 0 else total - st
            ahead = sorted(((m - at) * d, s) for m, s in [(m, s) for m, s in marks] if (m - at) * d > 900.0) if False else \
                sorted([((m - at) * d, s["name"].upper()) for m, s in marks if (m - at) * d > 900.0])
            if ahead:
                add("d_%s_%d" % (chain, k), chain, at, ["%s   %d km" % (n, max(1, round(m / 1000.0))) for m, n in ahead[:2]], 3.6, 0.7 * len(ahead[:2]) + 0.3)
            add("v_%s_%d" % (chain, k), chain, at + d * 260.0, ["80"], 1.1, 1.1, "speed", 2.2)
            add("m_%s_%d" % (chain, k), chain, at + d * 420.0, ["NH 48"], 1.4, 0.8, "marker", 2.2)
            k += 1
        for s in spots:
            if s["name"] and s["kind"] in ("village", "hamlet"):
                dist, st, _ = al.nearest(net.mid, s["en"], net.mid_cum)
                if dist < 700.0:
                    add("p_%s_%d" % (chain, s["id"]), chain, st - d * 200.0, [s["name"].upper()] + ([s["kn"]] if s["kn"] else []), 2.8, 1.2, "place", 2.4)
    out = []
    for s in signs:                      # two boards never stand closer than 22 m on the same side
        if all(math.hypot(s["pos"][0] - o["pos"][0], s["pos"][2] - o["pos"][2]) > 22.0 for o in out):
            out.append(s)
    return out


# ------------------------------------------------------------------ output
def pack_land(cells, cell_m, grid, trees):
    """(header for map.json, bytes of land.bin)."""
    order = sorted(cells, key=lambda c: (c[1], c[0]))
    head, body, tree_rows = [], [], []
    counts = []
    for cx, cz in order:
        head += [cx, cz]
        i0 = int(round((cx * cell_m - grid.x0) / grid.step))
        j0 = int(round((-cz * cell_m - grid.y0) / grid.step))           # north edge
        for r in range(SIDE):
            j = min(max(j0 - r, 0), grid.ny - 1)
            for i in range(i0, i0 + SIDE):
                body.append(round(grid.h[j * grid.nx + min(max(i, 0), grid.nx - 1)], 2))
        rows = trees.get((cx, cz), [])
        counts.append(len(rows))
        for t in rows:
            tree_rows += [t[0], t[1], -t[2], t[3], float(t[4])]
    raw = struct.pack("<%df" % (len(body) + len(tree_rows)), *(body + tree_rows))
    blob = gzip.compress(raw, 9, mtime=0)
    return {"file": "land.bin", "side": SIDE, "cells": head, "tree_counts": counts, "raw_bytes": len(raw)}, blob
