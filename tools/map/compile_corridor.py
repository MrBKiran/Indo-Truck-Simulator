"""Stage 2: compile one corridor into the game's map data. Standard library only.

    python -I tools/map/compile_corridor.py --config tools/map/corridors/nh48_sira.json \
        --raw ../map_data/raw --out map/nh48_sira

Inputs : the corridor config, the raw Overpass JSON and the SRTM tile (digests checked against provenance.json).
Outputs: <out>/map.json        roads, graph, terrain, median, scenery, signs, facility (game coordinates)
         <out>/manifest.json   sources, licences, digests, rules, verification summary, review status
         <out>/verification.json and VERIFY.txt   every check with its measured numbers
         <out>/credits.txt     attribution text shown by the game
Game frame: x east, y up, z south (z = -north). The compiler works in (E, N) and converts when writing.
Running it twice on the same inputs gives byte-identical map.json (the manifest holds the only timestamp).
"""
import argparse
import hashlib
import json
import math
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import alignment as al        # noqa: E402
import authored               # noqa: E402
import dem                    # noqa: E402
import geo                    # noqa: E402
import long_corridor as lc    # noqa: E402
import osm_graph              # noqa: E402
import profile                # noqa: E402
import streets                # noqa: E402
import terrain                # noqa: E402
import verify                 # noqa: E402

VERSION = "0.1.0"
CELL_M = 250.0
GRID_M = 10.0
MARGIN_M = 120.0
LICENCES = {
    "osm": "Road network and amenity points: (c) OpenStreetMap contributors, Open Database Licence 1.0 (https://www.openstreetmap.org/copyright).",
    "srtm": "Elevation: SRTM 1 arc-second, NASA/USGS, public domain, served from the AWS Terrain Tiles bucket (skadi/N13/N13E076.hgt.gz).",
    "game": "Everything else in this map (cross sections, markings, signs, the dhaba, turn-arounds, trees, poles) is original game content.",
}


def sha256_bytes(b):
    return hashlib.sha256(b).hexdigest()


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def r2(v):
    return round(float(v), 2)


# ------------------------------------------------------------------ cross sections
def surface_of(e, tpl):
    """Surface extents (m, left and right of the direction of travel) and marking class for an edge."""
    k, lw = e["kind"], tpl["lane_width_m"]
    if k == "carriageway":
        half = e["lanes"] * lw / 2.0
        return {"wl": half + tpl["outer_shoulder_m"], "wr": half + tpl["inner_shoulder_m"], "pl": half, "pr": half, "mark": "nh", "drive_off": lw * (e["lanes"] - 1) / 2.0}
    if k == "road":
        half = max(e["lanes"], 2) * lw / 2.0
        if e["oneway"]:                                     # one half of a divided street: lane lines, median on the right, keep to the left lane
            return {"wl": half + 1.0, "wr": half + 0.5, "pl": half, "pr": half, "mark": "one_way", "drive_off": half - lw / 2.0}
        if e["cls"] == "unclassified" and str(e.get("tags", {}).get("lanes", "")) != "2":        # village road: one and a half lanes, no paint
            return {"wl": 3.75, "wr": 3.75, "pl": 2.75, "pr": 2.75, "mark": "none", "drive_off": 1.3}
        return {"wl": half + 1.0, "wr": half + 1.0, "pl": half, "pr": half, "mark": "two_way", "drive_off": lw / 2.0}
    if k == "service":
        return {"wl": 3.5, "wr": 3.5, "pl": 3.0, "pr": 3.0, "mark": "none", "drive_off": 0.0 if e["oneway"] else 1.5}
    if k == "link" and not e["oneway"]:
        return {"wl": 4.5, "wr": 4.5, "pl": lw, "pr": lw, "mark": "two_way", "drive_off": lw / 2.0}
    if k == "link":
        return {"wl": 3.75, "wr": 3.75, "pl": 2.75, "pr": 2.75, "mark": "edge", "drive_off": 0.0}
    return {"wl": 4.0, "wr": 4.0, "pl": 3.5, "pr": 3.5, "mark": "edge", "drive_off": 0.0}


def station_of(net, p):
    return al.nearest(net.mid, p, net.mid_cum)[1]


# ------------------------------------------------------------------ lifts, heights
def plan_lifts(net, ground, cfg):
    """Crossings where an NH-48 bridge must clear another drivable road: merged per crossing, with the height the deck must reach."""
    groups = []
    for c in sorted(net.crossings, key=lambda c: c["station"]):
        if c["shared_node"] or not c["nh_bridge"] or (str(c["other_class"]).endswith("_link") and not cfg.get("long")):
            continue
        if c["station"] < 30 or c["station"] > net.mid_cum[-1] - 30:
            continue
        if groups and abs(groups[-1]["station"] - c["station"]) < 40:
            g = groups[-1]
            g["ways"].append(c["other_way"])
            g["points"].append(c["point"])
            g["station"] = sum(station_of(net, p) for p in g["points"]) / len(g["points"])
        else:
            groups.append({"station": c["station"], "ways": [c["other_way"]], "points": [c["point"]], "class": c["other_class"]})
    rules = cfg["rules"]
    for g in groups:
        way = net.ways[g["ways"][0]]
        pts = [net.node_en[n] for n in way["nodes"]]
        cum = al.cumulative(pts)
        _, s0, _ = al.nearest(pts, g["points"][0], cum)
        samples = []
        for off in (-100.0, -70.0, -45.0, 45.0, 70.0, 100.0):
            s = min(max(s0 + off, 0.0), cum[-1])
            p, _ = al.point_at(pts, cum, s)
            samples.append(ground(p[0], p[1]))
        g["cross_ground"] = max(samples)
        g["required_top"] = g["cross_ground"] + rules["clearance_m"] + rules["deck_m"] + (0.6 if cfg.get("long") else 0.0)
    return groups


def ranges_from_flags(cum, flags):
    out, start = [], None
    for i, f in enumerate(flags):
        if f and start is None:
            start = i
        if not f and start is not None:
            out.append([r2(cum[start]), r2(cum[i - 1])])
            start = None
    if start is not None:
        out.append([r2(cum[start]), r2(cum[-1])])
    return out


def max_grade(h, pts, window_m=10.0):
    cum = al.cumulative(pts)
    worst = 0.0
    j = 0
    for i in range(len(h)):
        while j < len(h) - 1 and cum[j] - cum[i] < window_m:
            j += 1
        if cum[j] - cum[i] >= window_m * 0.5:
            worst = max(worst, abs(h[j] - h[i]) / (cum[j] - cum[i]))
    return worst


# ------------------------------------------------------------------ the compiler proper
def compile_corridor(cfg, doc, tile, frame, detail=None):
    net = osm_graph.build(doc, cfg, frame)
    notes = list(net.notes)
    if cfg.get("long"):
        notes += lc.contract_short(net)
        notes += assume_underpasses(net)
    notes += authored.add_turnarounds(net, cfg)
    facility = authored.add_facility(net, cfg, frame)
    tpl, rules = cfg["template"], cfg["rules"]

    net.nb_cum, net.sb_cum = al.cumulative(net.nb), al.cumulative(net.sb)
    for e in net.edges:
        e.update(surface_of(e, tpl))
        e["speed_kmh"] = rules["speed_kmh"][e["kind"]]

    # ---- grid bounds (multiples of the cell size so cells line up with the grid)
    allp = [p for e in net.edges for p in e["pts"]]
    e_min = math.floor((min(p[0] for p in allp) - MARGIN_M) / CELL_M) * CELL_M
    e_max = math.ceil((max(p[0] for p in allp) + MARGIN_M) / CELL_M) * CELL_M
    n_min = math.floor((min(p[1] for p in allp) - MARGIN_M) / CELL_M) * CELL_M
    n_max = math.ceil((max(p[1] for p in allp) + MARGIN_M) / CELL_M) * CELL_M

    def raw_ground(e, n):
        lat, lon = frame.to_wgs84(e, -n)
        return tile.height(lat, lon)
    cells = lc.cells_near(net.edges, CELL_M, cfg.get("land_ring", 2)) if cfg.get("long") else None
    if cells:
        e_min, e_max = min(c[0] for c in cells) * CELL_M, (max(c[0] for c in cells) + 1) * CELL_M
        n_min, n_max = -(max(c[1] for c in cells) + 1) * CELL_M, -min(c[1] for c in cells) * CELL_M
        base = lc.build_base((e_min, n_min, e_max, n_max), GRID_M, CELL_M, cells, frame, tile)
    else:
        base = terrain.build_base((e_min, n_min, e_max, n_max), GRID_M, raw_ground)

    def ground(e, n):
        return base.at(e, n)

    # ---- main carriageway profile
    lifts = plan_lifts(net, ground, cfg)
    prof, lift_info = profile.main_profile(net, ground, [(g["station"], g["required_top"]) for g in lifts])
    ds = net.mid_cum[-1] / (len(prof) - 1)

    def prof_at(st):
        f = min(max(st / ds, 0.0), len(prof) - 1.0)
        i = min(int(f), len(prof) - 2)
        return prof[i] * (1 - (f - i)) + prof[i + 1] * (f - i)

    def node_h(nid):
        n = net.nodes[nid]
        if n["kind"] in ("carriageway", "attach") or nid in ("nb_in", "nb_out", "sb_in", "sb_out"):
            return prof_at(station_of(net, n["en"]))
        return ground(n["en"][0], n["en"][1])

    # facility pad height: the two road nodes' mean ground height, held flat
    fh_in = ground(*net.nodes["F1_in"]["en"])
    fh_out = ground(*net.nodes["F1_out"]["en"])
    pad_h = (fh_in + fh_out) / 2.0
    nh = {nid: node_h(nid) for nid in net.nodes}
    nh["F1_a0"] = nh["F1_a1"] = pad_h

    # ---- edge heights, bridges, skip sets
    crossings = [c for c in net.crossings if not c["shared_node"] and c["nh_bridge"]]
    caps = {}                   # under every NH-48 bridge: how high the road below may be
    if cells:
        for e in net.edges:
            if e["kind"] == "carriageway":
                continue
            for c in crossings:
                if c["other_way"] in e["osm_ways"]:
                    d, s, _ = al.nearest(e["pts"], c["point"])
                    if d < 3.0:
                        caps.setdefault(e["id"], []).append((s, prof_at(c["station"]) - rules["deck_m"] - rules["clearance_m"] + 0.3))
        lc.ease_nodes(net, nh, caps)
    for e in net.edges:
        if e["kind"] == "carriageway":
            sts = [station_of(net, p) for p in e["pts"]]
            e["h"] = [prof_at(s) for s in sts]
            ext = rules["bridge_extend_m"]
            spans = [(s["s0"] - ext, s["s1"] + ext) for s in net.structures if s["chain"] == e["chain"]]
            flags = [any(a <= s <= b for a, b in spans) for s in sts]
            cum = al.cumulative(e["pts"])
            e["bridges"] = ranges_from_flags(cum, flags)
            e["skip"] = {i for i in range(len(flags) - 1) if flags[i] or flags[i + 1]}
        else:
            skips = []
            for c in crossings:
                if c["other_way"] in e["osm_ways"]:
                    d, s, _ = al.nearest(e["pts"], c["point"])
                    if d < 3.0:
                        skips.append((s - 30.0, s + 30.0))
            if e.get("authored") and e["kind"] == "access":
                gfn = lambda a, b: pad_h        # noqa: E731
            else:
                gfn = ground
            e["h"] = profile.side_profile(e["pts"], gfn, nh[e["from"]], nh[e["to"]], skips)
            if cells and not e.get("authored"):
                e["h"] = lc.ease_profile(e["pts"], e["h"], caps.get(e["id"], ()))
            e["bridges"] = []
            e["skip"] = set()

    if cells and cfg.get("street_reach_m"):
        notes += streets.add_streets(net, doc, cfg, frame, ground, cfg["street_reach_m"])
    # ---- terrain with road platforms and the facility pad
    pads = [{"poly": [tuple(p) for p in facility["apron"]], "h": pad_h}]
    for b in facility["bays"]:
        pads.append({"poly": [tuple(p) for p in b["poly"]], "h": pad_h})
    pads.append({"poly": [tuple(p) for p in facility["building"]["poly"]], "h": pad_h})
    roads = [{"pts": e["pts"], "h": e["h"], "wl": e["wl"], "wr": e["wr"], "skip": e["skip"]} for e in net.edges]
    final = terrain.apply_platforms(base, roads, pads, lc.near_mask(base, roads, pads) if cells else None)
    notes.append("ground lowered at %d grid points in %d passes to keep it off the road surfaces" % terrain.clear_roads(final, roads))

    # ---- scenery
    blocks = [pad["poly"] for pad in pads]
    buildings = place_buildings(net, doc, cfg, frame, final, roads, facility, pad_h)
    land, blobs = None, {}
    if cells:
        spots = lc.places(doc, frame)
        taken = pads + [{"poly": house_poly(b)} for b in buildings] + [{"poly": square(c["e"], c["n"], c["r"])} for c in cfg.get("keep_clear", [])]
        gap = RoadGap(roads)
        if detail:
            buildings += streets.footprints(detail, frame, final, gap, taken, cells, CELL_M)
        buildings += lc.settle(net, spots, final, roads, taken, cfg["scenery"]["seed"])
        by_cell = lc.place_trees(cfg["scenery"]["seed"], cells, CELL_M, final, roads, pads, buildings, cfg["scenery"]["tree_spacing_m"])
        trees = [t for c in sorted(by_cell) for t in by_cell[c]]
        land, blobs["land.bin"] = lc.pack_land(cells, CELL_M, final, by_cell)
    else:
        trees = terrain.place_trees(cfg["scenery"]["seed"], (e_min, n_min, e_max, n_max), final, roads, pads, blocks,
                                    spacing=cfg["scenery"]["tree_spacing_m"])
    gap = RoadGap(roads)
    narrow_verges(net)
    named = [p for p in lc.places(doc, frame) if p["name"] and gap(p["en"], 400.0) < 399.0]
    extra = {"places": [{"name": p["name"], "kind": p["kind"], "x": r2(p["en"][0]), "z": r2(-p["en"][1])} for p in named], "streets": [e for e in net.edges if e["kind"] == "street"], "islands": streets.islands(net),
             "pylons": streets.pylons(detail, frame, final, gap, cells, CELL_M) if cells and detail else []}
    poles = place_poles(net, final, gap, [house_poly(b) for b in buildings] + blocks)
    signs = make_signs(net, cfg, facility, prof_at, nh)
    if cells:
        taken_at = [s["pos"] for s in signs]
        signs += [s for s in lc.road_signs(net, cfg, spots, chain_point, prof_at)
                  if all(math.hypot(s["pos"][0] - q[0], s["pos"][2] - q[2]) > 22.0 for q in taken_at)]
    signs = clear_signs(signs, gap, final)
    closures = make_closures(net, nh)

    out = assemble(net, cfg, frame, final, base, facility, pad_h, trees, buildings, poles, signs, closures, prof, lifts, lift_info, notes,
                   (e_min, n_min, e_max, n_max), extra)
    if cells:
        out["land"] = land
        out["trees"] = []
        out["terrain"]["h_cm"] = []
    ctx = {"trees": [[t[0], t[1], -t[2], t[3], t[4]] for t in trees], "blobs": blobs, "net": net, "doc": doc, "tile": tile, "frame": frame, "cfg": cfg, "prof": prof, "lifts": lifts, "lift_info": lift_info,
           "nh": nh, "pad_h": pad_h, "roads": roads, "ground": ground, "final": final, "base": base, "facility": facility, "gap": gap}
    return out, ctx


def square(e, n, r):
    r *= 0.8
    return [(e - r, n - r), (e + r, n - r), (e + r, n + r), (e - r, n + r)]


def house_poly(b):
    """Footprint of a building record in (E, N)."""
    c, s = math.cos(b["yaw_en"]), math.sin(b["yaw_en"])
    x, y = b["centre"][0], -b["centre"][1]
    hx, hz = b["half"]
    return [(x + c * u - s * v, y + s * u + c * v) for u, v in ((-hx, -hz), (hx, -hz), (hx, hz), (-hx, hz))]


def assume_underpasses(net):
    """A road that crosses NH 48 with no shared junction and no bridge tag on either way must pass over or under it.
    The game takes it under, like the tagged ones nearby, and the report lists it for a person to check."""
    known = {(c["other_way"], round(c["station"] / 60.0)) for c in net.crossings if c["nh_bridge"]}
    notes = []
    for c in net.crossings:
        if c["shared_node"] or c["nh_bridge"]:
            continue
        c["nh_bridge"] = True
        k = round(c["station"] / 60.0)
        if any((c["other_way"], q) in known for q in (k - 1, k, k + 1)):
            pass
        else:
            if any(o.get("assumed") and o["other_way"] == c["other_way"] and abs(o["station"] - c["station"]) < 120.0 for o in net.crossings):
                c["assumed"] = True
                continue
            c["assumed"] = True
            notes.append("assumed an underpass at station %d (way %d): the data tags no bridge" % (c["station"], c["other_way"]))
        for chain in ("nb", "sb"):
            if not any(s["chain"] == chain and s["s0"] - 5.0 <= c["station"] <= s["s1"] + 5.0 for s in net.structures):
                net.structures.append({"chain": chain, "s0": c["station"] - 12.0, "s1": c["station"] + 12.0, "way": c["nh_way"], "layer": 1})
    return notes


def to_game(pts, hs):
    return [[r2(p[0]), r2(h), r2(-p[1])] for p, h in zip(pts, hs)]


def flat(rows):
    return [v for row in rows for v in row]


def place_buildings(net, doc, cfg, frame, final, roads, facility, pad_h):
    """Generic roadside buildings at mapped fuel / eatery / services points. Names and brands are never copied."""
    sizes = {"fuel": (14.0, 8.0, 5.0), "eatery": (10.0, 7.0, 4.2), "services": (12.0, 8.0, 4.5)}
    idx = terrain.index_roads(roads)
    out = []
    for el in doc["elements"]:
        if el["type"] != "node" or "tags" not in el or not osm_graph.inside(cfg, el["lat"], el["lon"]):
            continue
        t = el["tags"]
        kind = "fuel" if t.get("amenity") == "fuel" else ("eatery" if t.get("amenity") in ("restaurant", "fast_food", "cafe") else
                                                          ("services" if t.get("highway") in ("services", "rest_area") else None))
        if not kind:
            continue
        x, z = frame.to_local(el["lat"], el["lon"])
        p = (x, -z)
        best = None
        for (ei, si), d, tt, q in idx.near(p, 60.0):
            if best is None or d < best[0]:
                a, b = roads[ei]["pts"][si], roads[ei]["pts"][si + 1]
                best = (d, ei, si, a, b, q)
        if best is None:
            continue
        d, ei, si, a, b, q = best
        L = al.dist(a, b) or 1.0
        tan = ((b[0] - a[0]) / L, (b[1] - a[1]) / L)
        ln = al.left_normal(tan)
        side = 1.0 if ((p[0] - q[0]) * ln[0] + (p[1] - q[1]) * ln[1]) >= 0 else -1.0
        sx, sz, hgt = sizes[kind]
        need = max(roads[ei]["wl"], roads[ei]["wr"]) + 2.5 + sz / 2.0
        if d < need:
            p = (q[0] + ln[0] * side * need, q[1] + ln[1] * side * need)
        if any(al.dist(p, (o["_e"], o["_n"])) < 10.0 for o in out):
            continue
        if not all(far_from_roads(p, roads, idx, 0.5 * math.hypot(sx, sz) + 2.0, skip_ei=ei, net=net) for _ in (0,)):
            continue
        yaw = math.atan2(tan[1], tan[0])
        base_h = min(final.at(p[0] + dx, p[1] + dz) for dx in (-sx / 2, sx / 2) for dz in (-sz / 2, sz / 2))
        out.append({"_e": p[0], "_n": p[1], "id": "osm%d" % el["id"], "kind": kind, "centre": [r2(p[0]), r2(-p[1])], "half": [sx / 2.0, sz / 2.0],
                    "yaw_en": r2(yaw), "base": r2(base_h), "height": hgt, "source": "OSM %s point (name and brand not used)" % kind})
    hall = facility["building"]
    poly = hall["poly"]
    cx = sum(p[0] for p in poly) / 4.0
    cy = sum(p[1] for p in poly) / 4.0
    ux = (poly[1][0] - poly[0][0], poly[1][1] - poly[0][1])
    ln_u = math.hypot(*ux)
    vx = (poly[3][0] - poly[0][0], poly[3][1] - poly[0][1])
    out.append({"_e": cx, "_n": cy, "id": "F1_hall", "kind": "dhaba_hall", "centre": [r2(cx), r2(-cy)], "half": [ln_u / 2.0, math.hypot(*vx) / 2.0],
                "yaw_en": r2(math.atan2(ux[1], ux[0])), "base": r2(pad_h), "height": hall["height_m"], "source": "authored (fictional)"})
    for o in out:
        o.pop("_e", None)
        o.pop("_n", None)
    return out


def far_from_roads(p, roads, idx, clearance, skip_ei, net):
    for (ei, si), d, tt, q in idx.near(p, clearance + 12.0):
        if ei == skip_ei:
            continue
        if d < max(roads[ei]["wl"], roads[ei]["wr"]) + clearance:
            return False
    return True


class RoadGap:
    """How far a spot is from the nearest road surface of any kind, bridges included."""

    def __init__(self, roads):
        self.roads = [dict(r, skip=()) for r in roads]
        self.idx = terrain.index_roads(self.roads, 32.0)

    def __call__(self, p, reach=6.0):
        """Metres from p to the edge of the nearest road; negative on a road, `reach` when nothing is that near."""
        best = reach
        for (ei, si), d, tt, q in self.idx.near(p, reach + 8.0):
            r = self.roads[ei]
            a, b = r["pts"][si], r["pts"][si + 1]
            cross = (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])
            best = min(best, d - (r["wl"] if cross > 0 else r["wr"]))
        return best


def narrow_verges(net):
    """Where another road runs close beside a road, its soil edge would lie on that road's tarmac. Adds e["narrow"]:
    [[vertex, left, right], ...], the strip's half widths at the vertices where they have to be smaller."""
    edges = net.edges
    idx = al.SegIndex(24.0)
    for ei, e in enumerate(edges):
        for si in range(len(e["pts"]) - 1):
            idx.add((ei, si), e["pts"][si], e["pts"][si + 1])
    for ei, e in enumerate(edges):
        rows, tan = [], al.tangents(e["pts"])
        for i, (p, t) in enumerate(zip(e["pts"], tan)):
            if any(k in e["skip"] for k in (i - 1, i)):
                continue
            near = [tag for tag, d, tt, q in idx.near(p, max(e["wl"], e["wr"]) + 6.0) if tag[0] != ei]
            if not near:
                continue
            w = []
            for side, full, paved in ((1.0, e["wl"], e["pl"]), (-1.0, e["wr"], e["pr"])):
                at = paved + 0.3
                got = full
                while at < full + 0.29:
                    s = (p[0] - t[1] * at * side, p[1] + t[0] * at * side)
                    for oi, si in near:
                        o = edges[oi]
                        a, b = o["pts"][si], o["pts"][si + 1]
                        dx, dy = b[0] - a[0], b[1] - a[1]
                        u = max(0.0, min(1.0, ((s[0] - a[0]) * dx + (s[1] - a[1]) * dy) / max(dx * dx + dy * dy, 1e-9)))
                        if math.hypot(a[0] + dx * u - s[0], a[1] + dy * u - s[1]) < max(o["pl"], o["pr"]) + 0.1:
                            got = max(paved + 0.1, at - 0.3)
                            break
                    if got < full:
                        break
                    at += 0.3
                w.append(got)
            if w[0] < e["wl"] or w[1] < e["wr"]:
                rows.append([i, r2(w[0]), r2(w[1])])
        if rows:
            e["narrow"] = rows


POLE_STEP_M = 45.0
POLE_GAP_M = 1.2            # between a pole and the edge of any road
WIRE_MAX_M = 100.0


def place_poles(net, final, gap, blocks):
    """Electricity poles along the village and service roads: [x, y, z, direction of the line, 1 when a wire runs back to
    the pole before it]. A spot on another road, at a junction or against a building is moved along the road or left out.
    Positions are decoration, not mapped poles."""
    out = []
    boxes = [(min(q[0] for q in b) - 3.0, min(q[1] for q in b) - 3.0, max(q[0] for q in b) + 3.0, max(q[1] for q in b) + 3.0, b) for b in blocks]
    bins = {}
    for bx in boxes:
        for i in range(int(bx[0] // 50.0), int(bx[2] // 50.0) + 1):
            for j in range(int(bx[1] // 50.0), int(bx[3] // 50.0) + 1):
                bins.setdefault((i, j), []).append(bx)
    taken = {}

    def free(q):
        if gap(q) < POLE_GAP_M:
            return False
        for bx in bins.get((int(q[0] // 50.0), int(q[1] // 50.0)), ()):
            if bx[0] < q[0] < bx[2] and bx[1] < q[1] < bx[3] and terrain.poly_distance(q, bx[4]) < 0.8:
                return False
        c = (int(q[0] // 20.0), int(q[1] // 20.0))
        return not any(al.dist(q, o) < 16.0 for i in range(c[0] - 1, c[0] + 2) for j in range(c[1] - 1, c[1] + 2) for o in taken.get((i, j), ()))

    for e in net.edges:
        if e["kind"] not in ("road", "service") or e.get("authored"):
            continue
        cum = al.cumulative(e["pts"])
        s, last = 22.0, None
        while s < cum[-1] - 10.0:
            for shift in (0.0, 7.0, -7.0, 14.0, -14.0):
                if not 6.0 < s + shift < cum[-1] - 6.0:
                    continue
                p, t = al.point_at(e["pts"], cum, s + shift)
                ln = al.left_normal(t)
                off = -(e["wr"] + 1.6)
                q = (p[0] + ln[0] * off, p[1] + ln[1] * off)
                if free(q):
                    wire = 1 if last is not None and al.dist(last, q) <= WIRE_MAX_M else 0
                    out.append([r2(q[0]), r2(final.at(q[0], q[1])), r2(-q[1]), r2(math.atan2(t[0], -t[1])), wire])
                    taken.setdefault((int(q[0] // 20.0), int(q[1] // 20.0)), []).append(q)
                    last = q
                    break
            s += POLE_STEP_M
    return out


SIGN_GAP_M = 1.0


def clear_signs(signs, gap, final):
    """Moves every sign that would stand on a slip road or a side road out to the verge beyond it, or a little along the
    road; a sign without a free spot is left out."""
    out = []
    for s in signs:
        x, y, z = s["pos"]
        left, back = (-s["face"][1], s["face"][0]), s["face"]
        spots = [(a, b) for b in (0.0, 12.0, -12.0, 25.0, -25.0, 40.0) for a in (0.0, 1.0, 2.0, 3.5, 5.0, 7.0, 9.0, 11.0, 13.0)]
        for a, b in spots:
            q = (x + left[0] * a + back[0] * b, -(z + left[1] * a + back[1] * b))
            if gap(q) >= SIGN_GAP_M:
                if a or b:
                    base = min(s["base_y"], final.at(q[0], q[1]) + 0.1)
                    s = dict(s, pos=[r2(q[0]), r2(y), r2(-q[1])], base_y=r2(base), post_h=r2(y - base))
                out.append(s)
                break
    return out


def chain_point(net, chain, st, lat):
    """Position on a carriageway's centreline at midline station st, lat metres to the left of travel; plus travel tangent."""
    total = net.mid_cum[-1]
    if chain == "nb":
        pts, s = net.nb, st
    else:
        pts, s = net.sb, total - st
    cum = net.nb_cum if chain == "nb" else net.sb_cum
    s = s * cum[-1] / total
    p, t = al.point_at(pts, cum, s)
    ln = al.left_normal(t)
    return (p[0] + ln[0] * lat, p[1] + ln[1] * lat), t


def make_signs(net, cfg, facility, prof_at, nh):
    total = net.mid_cum[-1]
    left = 7.75 + 1.6
    signs = []

    def add(sid, kind, chain, st, lat, lines, w, h, post=2.2):
        p, t = chain_point(net, chain, st, lat)
        signs.append({"id": sid, "kind": kind, "pos": [r2(p[0]), r2(prof_at(st) + post), r2(-p[1])], "base_y": r2(prof_at(st)),
                      "face": [r2(-t[0]), r2(t[1])], "lines": lines, "w": w, "h": h, "post_h": post})
    for chain, a, dest in (("nb", 70.0, "CHITRADURGA"), ("sb", total - 70.0, "TUMAKURU")):
        add("speed_" + chain, "speed", chain, a, left, ["80"], 1.1, 1.1)
        add("nh_" + chain, "marker", chain, a + 90.0 if chain == "nb" else a - 90.0, left, ["NH 48"], 1.4, 0.8)
        add("dest_" + chain, "board", chain, a + 150.0 if chain == "nb" else a - 150.0, left, [dest, "NH 48"], 3.2, 1.3, 2.6)
    exit_st = [a["station"] for a in net.attach if a["chain"] == "nb" and a["osm"] == cfg["facility"]["exit_osm_node"]]
    if exit_st:
        ex = exit_st[0]
        dist_to_dhaba = ex + 0.0
        for k, (back, text) in enumerate(((1000.0, "1 km"), (500.0, "500 m"), (150.0, "150 m"))):
            add("exit_%d" % k, "board", "nb", ex - back, left, ["EXIT  " + text, "SERVICE ROAD", cfg["facility"]["name"]], 3.4, 1.6, 2.6)
    f = facility
    signs.append({"id": "F1_front", "kind": "board", "pos": [r2(f["sign_front"][0]), r2(pad_height(f, nh) + 2.4), r2(-f["sign_front"][1])],
                  "base_y": r2(pad_height(f, nh)), "face": [r2(f["sign_front_face"][0]), r2(-f["sign_front_face"][1])],
                  "lines": [cfg["facility"]["name"], "TRUCKS  PARKING"], "w": 3.0, "h": 1.2, "post_h": 2.4})
    return signs


def pad_height(f, nh):
    return (nh["F1_a0"] + nh["F1_a1"]) / 2.0


def make_closures(net, nh):
    out = []
    for o in net.orphans:
        e = [x for x in net.edges if x["id"] == o["edge"]][0]
        if o["node"] == e["from"]:
            a, b = e["pts"][0], e["pts"][1]
        else:
            a, b = e["pts"][-1], e["pts"][-2]
        L = al.dist(a, b) or 1.0
        out.append({"node": o["node"], "edge": e["id"], "pos": [r2(a[0]), r2(nh[o["node"]]), r2(-a[1])],
                    "dir": [r2((a[0] - b[0]) / L), r2(-(a[1] - b[1]) / L)], "half_w": e["wl"], "why": o["why"]})
    return out


def assemble(net, cfg, frame, final, base, facility, pad_h, trees, buildings, poles, signs, closures, prof, lifts, lift_info, notes, bounds, extra):
    e_min, n_min, e_max, n_max = bounds
    edges = []
    for e in net.edges:
        if e["kind"] == "street":
            continue
        edges.append({
            "id": e["id"], "from": e["from"], "to": e["to"], "kind": e["kind"], "cls": e["cls"], "lanes": e["lanes"],
            "oneway": bool(e["oneway"]), "name": e.get("name", ""), "ref": e.get("ref", ""), "speed_kmh": e["speed_kmh"],
            "wl": e["wl"], "wr": e["wr"], "pl": e["pl"], "pr": e["pr"], "mark": e["mark"], "drive_off": e["drive_off"],
            "bridges": e["bridges"], "authored": bool(e.get("authored", False)), "fictional": bool(e.get("fictional", False)),
            "osm_ways": [int(w) for w in e["osm_ways"]], "chain": e.get("chain") or "",
            "pts": flat(to_game(e["pts"], e["h"])), **({"narrow": e["narrow"]} if "narrow" in e else {}),
        })
    nodes = {}
    for nid, n in sorted(net.nodes.items()):
        nodes[nid] = {"x": r2(n["en"][0]), "z": r2(-n["en"][1]), "kind": n["kind"], "osm": n["osm"]}
    nz = final.ny
    h_cm = []
    for j in range(nz - 1, -1, -1) if not cfg.get("long") else ():        # north (small z) first; long corridors use land.bin
        for i in range(final.nx):
            h_cm.append(int(round(final.h[j * final.nx + i] * 100.0)))
    mid_h = [profile_h for profile_h in prof]
    ext = cfg["rules"]["bridge_extend_m"]
    ds = net.mid_cum[-1] / (len(net.mid) - 1)
    spans = [(s["s0"] - ext, s["s1"] + ext) for s in net.structures]
    bridge_flags = [1 if any(a <= i * ds <= b for a, b in spans) else 0 for i in range(len(net.mid))]
    median = {"pts": flat(to_game(net.mid, mid_h)), "gap": [r2(s - 2.0 * 6.0) for s in net.spacing], "bridge": bridge_flags}
    fac = {k: v for k, v in facility.items() if k not in ("apron_uv", "bays", "building", "apron")}
    fac["pad_y"] = r2(pad_h)
    fac["apron"] = [[r2(p[0]), r2(-p[1])] for p in facility["apron"]]
    fac["bays"] = [{"id": b["id"], "kind": b["kind"], "poly": [[r2(p[0]), r2(-p[1])] for p in b["poly"]], "yaw_uv": r2(b["yaw_uv"])} for b in facility["bays"]]
    fac["building"] = {"id": facility["building"]["id"], "height_m": facility["building"]["height_m"], "poly": [[r2(p[0]), r2(-p[1])] for p in facility["building"]["poly"]]}
    fac["frame_uv"] = {k: [r2(c) for c in v] for k, v in facility["frame_uv"].items()}
    for k in ("sign_front", "sign_front_face"):
        fac.pop(k, None)
    out = {
        "schema": 1, "map_id": cfg["map_id"], "revision": cfg["revision"], "title": cfg["title"],
        "frame": {"zone": frame.zone, "origin_e": frame.origin_e, "origin_n": frame.origin_n, "note": "x = east, z = -north, y = up; metres from the origin"},
        "cell_m": CELL_M,
        "terrain": {"x0": r2(e_min), "z0": r2(-n_max), "step": GRID_M, "nx": final.nx, "nz": final.ny, "h_cm": h_cm},
        "template": cfg["template"], "rules": cfg["rules"],
        "nodes": nodes, "edges": edges, "median": median,
        "buildings": buildings, "poles": poles,
        "trees": [[t[0], t[1], -t[2], t[3], t[4]] for t in trees], "signs": signs, "closures": closures, "facility": fac,
        "lifts": lift_info, "notes": notes, "islands": extra["islands"], "places": extra["places"], "pylons": extra["pylons"],
        "streets": [{"id": e["id"], "from": e["from"], "to": e["to"], "wl": e["wl"], "wr": e["wr"], "pl": e["pl"], "pr": e["pr"], "osm_ways": e["osm_ways"],
                     "pts": flat(to_game(e["pts"], e["h"])), **({"narrow": e["narrow"]} if "narrow" in e else {})} for e in extra["streets"]],
    }
    return out


def dump(obj):
    return json.dumps(obj, separators=(",", ":"), sort_keys=True).encode("utf-8")


def read_provenance(raw):
    path = os.path.join(raw, "provenance.json")
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", required=True)
    ap.add_argument("--raw", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args(argv)
    t0 = time.time()
    with open(a.config, "r", encoding="utf-8") as f:
        cfg_bytes = f.read().encode("utf-8")
    cfg = json.loads(cfg_bytes)
    prov = read_provenance(a.raw)
    osm_path = os.path.join(a.raw, prov["osm"]["file"])
    dem_path = os.path.join(a.raw, prov["dem"]["file"])
    digests = {"osm": sha256_file(osm_path), "dem": sha256_file(dem_path)}
    if digests["osm"] != prov["osm"]["sha256"] or digests["dem"] != prov["dem"]["sha256"]:
        raise SystemExit("raw data does not match provenance.json; refusing to compile")
    with open(osm_path, "r", encoding="utf-8") as f:
        doc = json.load(f)
    tile = dem.Tile.load(dem_path, prov["dem"]["lat0"], prov["dem"]["lon0"])
    frame = geo.LocalFrame.around(cfg["origin"]["lat"], cfg["origin"]["lon"])
    detail = None
    if cfg.get("long") and "detail" in prov:
        path = os.path.join(a.raw, prov["detail"]["file"])
        if sha256_file(path) != prov["detail"]["sha256"]:
            raise SystemExit("raw detail data does not match provenance.json; refusing to compile")
        with open(path, "r", encoding="utf-8") as f:
            detail = json.load(f)
    out, ctx = compile_corridor(cfg, doc, tile, frame, detail)
    checks = verify.run_all(out, ctx, prov, digests)
    os.makedirs(a.out, exist_ok=True)
    body = dump(out)
    with open(os.path.join(a.out, "map.json"), "wb") as f:
        f.write(body)
    credits = "\n".join(["Indo Truck Simulator  -  map data credits", ""] + [LICENCES[k] for k in ("osm", "srtm", "game")] +
                        ["", "OSM extract: %s (Overpass %s, data timestamp %s)." % (prov["osm"]["file"], prov["osm"].get("overpass_version", "?"), prov["osm"].get("data_timestamp", "?")),
                         "Map is a game interpretation. Do not use it for navigation.", ""])
    with open(os.path.join(a.out, "credits.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write(credits)
    summary = {"pass": sum(1 for c in checks if c["status"] == "pass"), "fail": sum(1 for c in checks if c["status"] == "fail"),
               "review": sum(1 for c in checks if c["status"] == "review")}
    manifest = {
        "schema": 1, "map_id": cfg["map_id"], "revision": cfg["revision"], "title": cfg["title"],
        "compiler": {"name": "compile_corridor.py", "version": VERSION, "config_sha256": sha256_bytes(cfg_bytes),
                     "generated_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())},
        "files": {"map.json": {"sha256": sha256_bytes(body), "bytes": len(body)},
                  **{n: {"sha256": sha256_bytes(b), "bytes": len(b)} for n, b in ctx["blobs"].items()}},
        "sources": {"osm": {**prov["osm"], "sha256": digests["osm"]}, "dem": {**prov["dem"], "sha256": digests["dem"]}, **({"detail": prov["detail"]} if detail else {})},
        "licences": LICENCES, "attribution": "(c) OpenStreetMap contributors",
        "cell_m": CELL_M, "grid_m": GRID_M,
        "bounds": {"x0": out["terrain"]["x0"], "z0": out["terrain"]["z0"],
                   "x1": out["terrain"]["x0"] + (out["terrain"]["nx"] - 1) * GRID_M, "z1": out["terrain"]["z0"] + (out["terrain"]["nz"] - 1) * GRID_M},
        "verification": summary,
        "review": {"status": "unreviewed",
                   "note": "Compiler checks pass or fail by measurement. Nobody who knows this road has reviewed the result. Treat accuracy claims as unproven until that happens."},
    }
    with open(os.path.join(a.out, "manifest.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, indent=1, sort_keys=True)
    with open(os.path.join(a.out, "verification.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(checks, f, indent=1, sort_keys=True)
    text = verify.format_report(checks, cfg, out)
    with open(os.path.join(a.out, "VERIFY.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    for name, blob in ctx["blobs"].items():
        with open(os.path.join(a.out, name), "wb") as f:
            f.write(blob)
    print(text)
    print("compiled %s in %.1f s: map.json %d bytes, %d edges, %d nodes, %d trees" % (cfg["map_id"], time.time() - t0, len(body), len(out["edges"]), len(out["nodes"]), len(ctx["trees"])))
    return 1 if summary["fail"] else 0


if __name__ == "__main__":
    sys.exit(main())
