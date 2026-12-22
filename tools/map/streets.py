"""Town detail for long corridors, from the same OpenStreetMap area. Standard library only.

  streets    residential streets that open off the drivable roads: real lines, drawn and drivable, but not part of the
             route graph, so adding them never renumbers a road that game data refers to
  islands    the raised median between the two halves of a divided street
  footprints buildings whose outline is mapped (their height and look are invented)
  pylons     high-voltage towers at their mapped positions, with the lines between them
"""
import math

import alignment as al
import long_corridor as lc
import osm_graph
import profile
import terrain

STREET = {"wl": 2.75, "wr": 2.75, "pl": 2.25, "pr": 2.25, "mark": "none", "drive_off": 0.0}


def _keep_clear(cfg):
    return [((c["e"], c["n"]), c["r"]) for c in cfg.get("keep_clear", [])]


def add_streets(net, doc, cfg, frame, ground, reach):
    """Appends edges of kind "street" to net.edges. Returns notes."""
    idx = al.SegIndex(48.0)
    for ei, e in enumerate(net.edges):
        for si in range(len(e["pts"]) - 1):
            idx.add((ei, si), e["pts"][si], e["pts"][si + 1])
    clear = _keep_clear(cfg)

    def host(p, r):
        best = None
        for (ei, si), d, t, q in idx.near(p, r):
            if best is None or d < best[0]:
                best = (d, ei, si, t, q)
        return best

    runs, use = [], {}
    for w in doc["elements"]:
        if w["type"] != "way" or w.get("tags", {}).get("highway") not in ("residential", "living_street"):
            continue
        cur = []
        for n, g in zip(w["nodes"], w["geometry"]):
            p = osm_graph.node_xy(g["lat"], g["lon"], frame)
            near = host(p, reach)
            ok = osm_graph.inside(cfg, g["lat"], g["lon"]) and near is not None and not any(al.dist(p, c) < r for c, r in clear)
            if ok and net.edges[near[1]]["kind"] == "carriageway" and near[0] < 14.0:
                ok = False                                   # nothing residential opens straight onto the highway here
            if ok:
                cur.append((n, p))
            else:
                if len(cur) >= 2:
                    runs.append((w["id"], cur))
                cur = []
        if len(cur) >= 2:
            runs.append((w["id"], cur))
    for _, r in runs:
        for n in {n for n, _ in r}:
            use[n] = use.get(n, 0) + 1
    height, count, total = {}, 0, 0.0
    parts = []
    for wid, r in runs:
        cuts = [0] + [i for i in range(1, len(r) - 1) if use[r[i][0]] > 1] + [len(r) - 1]
        parts += [(wid, r[a:b + 1]) for a, b in zip(cuts, cuts[1:])]
    for wid, part in parts:
        for n, p in (part[0], part[-1]):
            if n not in height:
                h = host(p, 9.0)
                if h and h[0] < net.edges[h[1]]["pl"] + 1.5:
                    e = net.edges[h[1]]
                    height[n] = (h[4] if h[0] > 0.3 else p, e["h"][h[2]] * (1 - h[3]) + e["h"][h[2] + 1] * h[3])
                else:
                    height[n] = (p, ground(p[0], p[1]))
        (a, ha), (b, hb) = height[part[0][0]], height[part[-1][0]]
        pts = [p for _, p in part]
        if al.length(pts) < 9.0 or part[0][0] == part[-1][0] and al.length(pts) < 40.0:
            continue
        pts = osm_graph.smooth_side(pts, a, b)
        hs = lc.ease_profile(pts, profile.side_profile(pts, ground, ha, hb), ())
        e = osm_graph.make_edge("s%d_%d" % (wid, count), "s%d" % part[0][0], "s%d" % part[-1][0], pts, kind="street", chain=None, cls="residential",
                                lanes=1, oneway=False, ref="", station=None, name="", osm_ways=[wid], h=hs, bridges=[], skip=set(), speed_kmh=20, **STREET)
        net.edges.append(e)
        count += 1
        total += al.length(pts)
    return ["%d residential street pieces, %.1f km, within %.0f m of a drivable road" % (count, total / 1000.0, reach)]


def islands(net):
    """Raised medians: [[x, y, z, half width], ...] runs along the middle of every divided street, open at junctions."""
    ways = [e for e in net.edges if e["kind"] == "road" and e["oneway"]]
    idx, others = al.SegIndex(32.0), al.SegIndex(32.0)
    for ei, e in enumerate(ways):
        for si in range(len(e["pts"]) - 1):
            idx.add((ei, si), e["pts"][si], e["pts"][si + 1])
    rest = [e for e in net.edges if e["kind"] not in ("street", "carriageway")]
    for ei, e in enumerate(rest):
        for si in range(len(e["pts"]) - 1):
            others.add((ei, si), e["pts"][si], e["pts"][si + 1])

    def direction(e, si):
        a, b = e["pts"][si], e["pts"][si + 1]
        L = al.dist(a, b) or 1.0
        return ((b[0] - a[0]) / L, (b[1] - a[1]) / L)
    runs = []
    for ei, e in enumerate(ways):
        cum = al.cumulative(e["pts"])
        run = []
        steps = max(1, int(cum[-1] / 2.5))
        for k in range(steps + 1):
            s = cum[-1] * k / steps
            p, t = al.point_at(e["pts"], cum, s)
            row = None
            if t[0] + 0.3 * t[1] > 0.0:                      # one of the two halves lays the median for both
                best = None
                for (oi, si), d, tt, q in idx.near(p, 17.0):
                    u = direction(ways[oi], si)
                    if oi == ei or u[0] * t[0] + u[1] * t[1] > -0.85 or t[0] * (q[1] - p[1]) - t[1] * (q[0] - p[0]) > 0.0:
                        continue                             # not the other half, or not on the right of travel
                    if best is None or d < best[0]:
                        best = (d, oi, si, tt, q)
                if best:
                    o = ways[best[1]]
                    gap = best[0] - e["pr"] - o["pr"]
                    if gap > 0.7:
                        f = (e["pr"] + gap / 2.0) / best[0]
                        mid = (p[0] + (best[4][0] - p[0]) * f, p[1] + (best[4][1] - p[1]) * f)
                        hw = min(gap / 2.0 - 0.2, 6.0)
                        free = True
                        for (ri, si), d, tt, q in others.near(mid, hw + 9.0):
                            r = rest[ri]
                            u = direction(r, si)
                            if abs(u[0] * t[0] + u[1] * t[1]) < 0.9 and d < max(r["pl"], r["pr"]) + hw + 1.5:
                                free = False
                                break
                            if r is not e and r is not o and d < max(r["pl"], r["pr"]) + hw and not (r["kind"] == "road" and r["oneway"]):
                                free = False
                                break
                        if free:
                            i = min(range(len(cum)), key=lambda j: abs(cum[j] - s))
                            h = (e["h"][i] + o["h"][best[2]] * (1 - best[3]) + o["h"][best[2] + 1] * best[3]) / 2.0
                            row = [round(mid[0], 2), round(h, 2), round(-mid[1], 2), round(hw, 2)]
            if row:
                run.append(row)
            elif run:
                runs.append(run)
                run = []
        if run:
            runs.append(run)
    return [r for r in runs if len(r) >= 3]


def footprints(detail, frame, final, gap, taken, cells, cell_m):
    out = []
    for w in detail["elements"]:
        t = w.get("tags", {})
        if w["type"] != "way" or "building" not in t or t["building"] == "roof" or len(w["geometry"]) < 4:
            continue
        pts = [osm_graph.node_xy(g["lat"], g["lon"], frame) for g in w["geometry"]]
        a, b = max(zip(pts, pts[1:]), key=lambda s: al.dist(*s))
        L = al.dist(a, b)
        if L < 2.0:
            continue
        u = ((b[0] - a[0]) / L, (b[1] - a[1]) / L)
        us, vs = [p[0] * u[0] + p[1] * u[1] for p in pts], [-p[0] * u[1] + p[1] * u[0] for p in pts]
        hx, hz = (max(us) - min(us)) / 2.0, (max(vs) - min(vs)) / 2.0
        cu, cv = (max(us) + min(us)) / 2.0, (max(vs) + min(vs)) / 2.0
        c = (cu * u[0] - cv * u[1], cu * u[1] + cv * u[0])
        if not (2.0 <= hx <= 22.0 and 2.0 <= hz <= 16.0) or (int(math.floor(c[0] / cell_m)), int(math.floor(-c[1] / cell_m))) not in cells:
            continue
        corners = [(c[0] + u[0] * x - u[1] * y, c[1] + u[1] * x + u[0] * y) for x in (-hx, 0, hx) for y in (-hz, 0, hz)]
        if min(gap(q) for q in corners) < 0.8 or any(terrain.poly_distance(c, pad["poly"]) < math.hypot(hx, hz) + 2.0 for pad in taken):
            continue
        # the front looks at the nearest road
        yaw = math.atan2(u[1], u[0])
        front = [gap((c[0] - math.sin(y) * -d, c[1] + math.cos(y) * -d), 30.0) for y in (yaw, yaw + math.pi) for d in (hz + 1.0,)]
        if front[1] < front[0]:
            yaw += math.pi
        hs = [final.at(*q) for q in corners]
        if max(hs) - min(hs) > 2.5:
            continue
        floors = 1 + (w["id"] % 3 == 0) + (hx * hz > 80.0)
        out.append({"id": "osm%d" % w["id"], "kind": "house" if hx < 9.0 else "services", "centre": [round(c[0], 2), round(-c[1], 2)], "half": [round(hx, 2), round(hz, 2)],
                    "yaw_en": round(math.atan2(math.sin(yaw), math.cos(yaw)), 3), "base": round(min(hs), 2), "height": round(3.3 * floors, 1), "floors": floors, "tint": w["id"] % 8,
                    "source": "OSM building outline (height and look invented)"})
        taken.append({"poly": [corners[0], corners[2], corners[8], corners[6]]})
    return out


def pylons(detail, frame, final, gap, cells, cell_m):
    """[x, y, z, direction of the line, 1 when the line runs back to the tower before it]."""
    towers = {n["id"] for n in detail["elements"] if n["type"] == "node" and n.get("tags", {}).get("power") == "tower"}
    out, done = [], set()
    for w in sorted((w for w in detail["elements"] if w["type"] == "way" and w.get("tags", {}).get("power") == "line"), key=lambda w: w["id"]):
        line = [(n, osm_graph.node_xy(g["lat"], g["lon"], frame)) for n, g in zip(w["nodes"], w["geometry"]) if n in towers]
        prev = False
        for i, (n, p) in enumerate(line):
            cell = (int(math.floor(p[0] / cell_m)), int(math.floor(-p[1] / cell_m)))
            if cell not in cells or n in done or gap(p) < 3.0:
                prev = False
                continue
            done.add(n)
            a, b = line[max(i - 1, 0)][1], line[min(i + 1, len(line) - 1)][1]
            out.append([round(p[0], 2), round(final.at(*p), 2), round(-p[1], 2), round(math.atan2(b[0] - a[0], -(b[1] - a[1])), 2), 1 if prev and al.dist(p, line[i - 1][1]) < 600.0 else 0])
            prev = True
    return out
