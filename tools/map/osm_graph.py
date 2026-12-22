"""Stage 1 of the corridor compiler: OpenStreetMap ways -> a clean directed road network (plan view only).

Input : the Overpass JSON snapshot (elements: ways with nodes/geometry/tags, relations with members) and the
        corridor config (window, buffer, template widths).
Output: a `Net` holding
          - the two NH-48 carriageway centrelines, re-laid on a smoothed midline with a clamped median
          - graph nodes and directed edges (side roads, ramps, service roads), joined at the carriageway lane edge
          - structures (OSM bridge ways) as station ranges, grade-separated crossings, orphaned ends
Coordinates here are (E, N) metres in the local frame (x east, y north). Heights come in stage 2.

Design document references: section 10 (three representations), 11 (route graph), 12 (geometry pass).
"""
import math

import alignment as al

DRIVABLE = {"trunk", "trunk_link", "primary", "primary_link", "secondary", "secondary_link",
            "tertiary", "tertiary_link", "unclassified", "service"}
LINK_CLASSES = {"trunk_link", "primary_link", "secondary_link", "tertiary_link"}
STEP = 5.0                       # polyline spacing of compiled centrelines, m


class Net:
    def __init__(self):
        self.mid = []            # smoothed midline of the two carriageways, S -> N, (E, N)
        self.spacing = []        # regularised carriageway centre spacing at each midline vertex
        self.raw_spacing = []
        self.nb = []             # north-bound (toward Chitradurga) carriageway centreline, travel direction
        self.sb = []             # south-bound (toward Tumakuru) carriageway centreline, travel direction
        self.nb_osm = []         # original OSM polylines (for deviation checks)
        self.sb_osm = []
        self.nodes = {}          # graph node id -> {"en": (E, N), "osm": id or None, "kind": str}
        self.edges = []          # edge dicts (see make_edge)
        self.attach = []         # carriageway attachments {"osm", "chain", "station", "node"}
        self.structures = []     # bridge ranges {"chain", "s0", "s1", "ways"}
        self.crossings = []      # grade-separated crossings {"nh_way", "other_way", "point", "station"}
        self.orphans = []        # dead / cut ends {"node", "edge", "why"}
        self.notes = []          # human-readable decisions the compiler made


def way_en(way, frame):
    out = []
    for p in way["geometry"]:
        x, z = frame.to_local(p["lat"], p["lon"])
        out.append((x, -z))
    return out


def node_xy(lat, lon, frame):
    x, z = frame.to_local(lat, lon)
    return (x, -z)


def inside(cfg, lat, lon):
    w = cfg["window"]
    return w["lat_min"] <= lat <= w["lat_max"] and w["lon_min"] <= lon <= w["lon_max"]


def oneway_of(tags):
    ow = tags.get("oneway", "no")
    if tags.get("junction") in ("roundabout", "circular"):
        return "yes"
    return ow


def chain_ways(ways):
    """Order oneway ways end-to-start into chains; returns a list of lists of ways."""
    by_first = {w["nodes"][0]: w for w in ways}
    last_nodes = {w["nodes"][-1] for w in ways}
    starts = [w for w in ways if w["nodes"][0] not in last_nodes]
    chains = []
    for s in starts:
        chain, w = [], s
        while w:
            chain.append(w)
            w = by_first.get(w["nodes"][-1])
        chains.append(chain)
    return chains


def build(doc, cfg, frame):
    net = Net()
    ref = cfg["main_ref"]
    ways = {e["id"]: e for e in doc["elements"] if e["type"] == "way"}
    main = [w for w in ways.values() if w["tags"].get("ref") == ref and w["tags"].get("highway") == "trunk"]
    chains = chain_ways(main)
    if len(chains) != 2:
        raise SystemExit("expected two %s carriageway chains in the extract, found %d" % (ref, len(chains)))

    def climbs(chain):
        a, b = chain[0]["geometry"][0], chain[-1]["geometry"][-1]
        return b["lat"] > a["lat"]
    nb_chain, sb_chain = (chains[0], chains[1]) if climbs(chains[0]) else (chains[1], chains[0])
    net.chain_ways = {"nb": nb_chain, "sb": sb_chain}

    # ---- window clip by node and unit conversion to (E, N)
    def clip(chain):
        pts, nodes = [], []
        for w in chain:
            for n, g in zip(w["nodes"], w["geometry"]):
                if inside(cfg, g["lat"], g["lon"]):
                    if nodes and nodes[-1] == n:
                        continue
                    x, z = frame.to_local(g["lat"], g["lon"])
                    pts.append((x, -z))
                    nodes.append(n)
        return pts, nodes
    nb_xy, nb_nodes = clip(nb_chain)
    sb_xy_down, sb_nodes = clip(sb_chain)
    sb_xy = list(reversed(sb_xy_down))                    # south -> north for pairing
    net.nb_osm, net.sb_osm = nb_xy, sb_xy_down

    # ---- midline and regularised spacing
    p_n = al.resample(nb_xy, STEP)
    mids, raw = [], []
    sb_cum = al.cumulative(sb_xy)
    for p in p_n:
        d, _, q = al.nearest(sb_xy, p, sb_cum)
        mids.append(((p[0] + q[0]) / 2.0, (p[1] + q[1]) / 2.0))
        raw.append(d)
    # trim ends where one chain stops short of the other (spacing blows up there)
    lo = 0
    while lo < len(raw) and raw[lo] > cfg["template"]["spacing_max_m"] * 1.6:
        lo += 1
    hi = len(raw) - 1
    while hi > lo and raw[hi] > cfg["template"]["spacing_max_m"] * 1.6:
        hi -= 1
    mids, raw = mids[lo:hi + 1], raw[lo:hi + 1]
    mid = al.gaussian_smooth(al.resample(mids, STEP), 40.0, STEP)
    mid = al.resample(mid, STEP)
    # spacing sampled on the final midline
    raw_s = al.moving_average(raw, 31)                    # 150 m
    t = cfg["template"]
    # resample the spacing to the midline's own vertex count by index fraction
    sp = []
    for i in range(len(mid)):
        f = i * (len(raw_s) - 1) / max(1, len(mid) - 1)
        i0 = int(f)
        i1 = min(i0 + 1, len(raw_s) - 1)
        sp.append(raw_s[i0] + (raw_s[i1] - raw_s[i0]) * (f - i0))
    spacing = [min(max(v, t["spacing_min_m"]), t["spacing_max_m"]) for v in sp]
    net.mid, net.spacing, net.raw_spacing = mid, spacing, raw
    tans = al.tangents(mid)
    net.nb = [(p[0] + al.left_normal(u)[0] * s / 2.0, p[1] + al.left_normal(u)[1] * s / 2.0) for p, u, s in zip(mid, tans, spacing)]
    sb_up = [(p[0] - al.left_normal(u)[0] * s / 2.0, p[1] - al.left_normal(u)[1] * s / 2.0) for p, u, s in zip(mid, tans, spacing)]
    net.sb = list(reversed(sb_up))
    mid_cum = al.cumulative(mid)
    net.mid_cum = mid_cum

    lane_off = t["lane_width_m"] * (t["lanes"] - 1) / 2.0 + 0.0          # centre of the outer lane from the carriageway centre
    net.outer_lane_off = lane_off

    # ---- which OSM nodes attach drivable roads to the carriageways
    side_ways = [w for w in ways.values() if w["tags"].get("highway") in DRIVABLE and w["tags"].get("ref") != ref]
    chain_of_node = {n: "nb" for n in nb_nodes}
    chain_of_node.update({n: "sb" for n in sb_nodes})
    node_en = {}
    for w in ways.values():
        for n, g in zip(w["nodes"], w["geometry"]):
            if n not in node_en:
                x, z = frame.to_local(g["lat"], g["lon"])
                node_en[n] = (x, -z)
    net.node_en = node_en

    buf = cfg["side_road_buffer_m"]
    towns = [(node_xy(a["lat"], a["lon"], frame), a["radius_m"]) for a in cfg.get("towns", [])]

    # squares of side `buf` that hold a midline point, and their neighbours: anything outside them is further away than buf
    close = {(int(math.floor(p[0] / buf)) + i, int(math.floor(p[1] / buf)) + j) for p in mid for i in range(-2, 3) for j in range(-2, 3)}

    def in_corridor(en):
        if any(al.dist(en, c) <= r for c, r in towns):
            return True
        return (int(math.floor(en[0] / buf)), int(math.floor(en[1] / buf))) in close and al.nearest(mid, en, mid_cum)[0] <= buf
    included = {}                                         # way id -> list of runs of node ids
    for w in side_ways:
        runs, cur = [], []
        for n, g in zip(w["nodes"], w["geometry"]):
            ok = inside(cfg, g["lat"], g["lon"]) and (n in chain_of_node or in_corridor(node_en[n]))
            if ok:
                cur.append(n)
            else:
                if len(cur) >= 2:
                    runs.append(cur)
                cur = []
        if len(cur) >= 2:
            runs.append(cur)
        if runs:
            included[w["id"]] = runs
    use = {}
    for wid, runs in included.items():
        for r in runs:
            for n in set(r):
                use[n] = use.get(n, 0) + 1
    key = {n for n, c in use.items() if c >= 2} | {n for n in use if n in chain_of_node}
    for wid, runs in included.items():
        for r in runs:
            key.add(r[0])
            key.add(r[-1])

    # carriageway attachment stations
    for n in sorted(key):
        if n in chain_of_node:
            d, s, q = al.nearest(mid, node_en[n], mid_cum)
            net.attach.append({"osm": n, "chain": chain_of_node[n], "station": s, "mid_dist": d})

    # ---- carriageway edges, split at attachments
    def lane_point(chain, s):
        p, u = al.point_at(mid, mid_cum, s)
        i = min(len(mid) - 1, int(round(s / (mid_cum[-1] / (len(mid) - 1)))))
        half = spacing[i] / 2.0
        ln = al.left_normal(u)
        sign = 1.0 if chain == "nb" else -1.0
        # outer lane centre: away from the median. nb: left (+ln). sb: right of the north-bound frame = -ln.
        return (p[0] + ln[0] * sign * (half + lane_off), p[1] + ln[1] * sign * (half + lane_off))

    net.lane_point = lane_point
    for chain in ("nb", "sb"):
        st = sorted({round(a["station"], 3) for a in net.attach if a["chain"] == chain})
        stops = [0.0] + [s for s in st if 8.0 < s < mid_cum[-1] - 8.0] + [mid_cum[-1]]
        centreline = net.nb if chain == "nb" else sb_up
        ccum = al.cumulative(centreline)
        node_at = {}
        for a in net.attach:
            if a["chain"] == chain:
                node_at[round(a["station"], 3)] = a["osm"]
        for k, (s0, s1) in enumerate(zip(stops, stops[1:])):
            n_pts = max(2, int(round((s1 - s0) / STEP)) + 1)
            seg = [al.point_at(centreline, ccum, s0 + (s1 - s0) * i / (n_pts - 1))[0] for i in range(n_pts)]
            south_end = "nb_in" if chain == "nb" else "sb_out"       # where traffic enters / leaves at the south
            north_end = "nb_out" if chain == "nb" else "sb_in"
            a_id = south_end if k == 0 else "n%d" % node_at.get(round(s0, 3), 0)
            b_id = north_end if k == len(stops) - 2 else "n%d" % node_at.get(round(s1, 3), 0)
            if chain == "sb":
                seg = list(reversed(seg))
                a_id, b_id = b_id, a_id
            for nid, pt in ((a_id, seg[0]), (b_id, seg[-1])):
                net.nodes.setdefault(nid, {"en": pt, "osm": None, "kind": "carriageway"})
            net.edges.append(make_edge("%s_%02d" % (chain, k), a_id, b_id, seg, kind="carriageway", chain=chain,
                                       cls="trunk", lanes=t["lanes"], oneway=True, ref=ref, drive_off=lane_off,
                                       station=(s0, s1), name=("NH 48 toward Chitradurga" if chain == "nb" else "NH 48 toward Tumakuru")))
    # sb edges were created south->north; reorder so ids read in travel order
    sb_edges = [e for e in net.edges if e["chain"] == "sb"]
    for i, e in enumerate(reversed(sb_edges)):
        e["id"] = "sb_%02d" % i

    # ---- side road edges
    ordinal = 0
    for wid, runs in included.items():
        w = ways[wid]
        tags = w["tags"]
        ow = oneway_of(tags)
        for run in runs:
            cuts = [i for i, n in enumerate(run) if (n in key) and 0 < i < len(run) - 1]
            bounds = [0] + cuts + [len(run) - 1]
            for a, b in zip(bounds, bounds[1:]):
                nodes_run = run[a:b + 1]
                pts = [node_en[n] for n in nodes_run]
                if ow == "-1":
                    nodes_run = list(reversed(nodes_run))
                    pts = list(reversed(pts))
                oneway = ow in ("yes", "-1", "1", "true")
                ends = []
                for n in (nodes_run[0], nodes_run[-1]):
                    if n in chain_of_node:
                        ach = [x for x in net.attach if x["osm"] == n][0]
                        lp = lane_point(ach["chain"], ach["station"])
                        net.nodes.setdefault("n%d" % n, {"en": lp, "osm": n, "kind": "attach"})
                        ends.append(lp)              # side roads join at the outer lane centre, not the carriageway centreline
                    else:
                        net.nodes.setdefault("n%d" % n, {"en": node_en[n], "osm": n, "kind": "junction"})
                        ends.append(net.nodes["n%d" % n]["en"])
                p0, p1 = ends
                pts = smooth_side(pts, p0, p1)
                cls = tags["highway"]
                lanes = int(tags["lanes"]) if str(tags.get("lanes", "")).isdigit() else (1 if cls in LINK_CLASSES else 2)
                kind = "link" if cls in LINK_CLASSES else ("service" if cls == "service" else "road")
                ordinal += 1
                net.edges.append(make_edge("w%d_%d" % (wid, ordinal), "n%d" % nodes_run[0], "n%d" % nodes_run[-1], pts,
                                           kind=kind, chain=None, cls=cls, lanes=lanes, oneway=oneway, ref=tags.get("ref", ""),
                                           station=None, name=tags.get("name", ""), osm_ways=[wid], tags=tags))

    # ---- orphaned ends (dead ends and cut ends)
    degree = {}
    for e in net.edges:
        degree[e["from"]] = degree.get(e["from"], 0) + 1
        degree[e["to"]] = degree.get(e["to"], 0) + 1
    for nid, deg in degree.items():
        if deg == 1 and nid not in ("nb_in", "nb_out", "sb_in", "sb_out"):
            e = [x for x in net.edges if nid in (x["from"], x["to"])][0]
            osm = net.nodes[nid]["osm"]
            why = "cut by the corridor boundary or buffer" if (osm is None or not _on_osm_endpoint(ways, osm)) else "dead end in the source data"
            net.orphans.append({"node": nid, "edge": e["id"], "why": why})
    find_structures(net, ways, chain_of_node, node_en, mid, mid_cum, nb_chain, sb_chain, cfg)
    find_crossings(net, ways, ref, node_en, frame, cfg)
    net.ways = ways
    return net


def _on_osm_endpoint(ways, osm):
    for w in ways.values():
        if w["nodes"][0] == osm or w["nodes"][-1] == osm:
            return True
    return False


def make_edge(eid, a, b, pts, **kw):
    e = {"id": eid, "from": a, "to": b, "pts": pts}
    e.update(kw)
    e.setdefault("osm_ways", [])
    return e


BLEND_M = 30.0


def smooth_side(pts, p0, p1):
    """Round OSM corners a little, resample every STEP metres, and pull both ends onto p0 / p1.
    An end moved from the OSM node onto the carriageway lane centre is blended in over BLEND_M so the
    side road does not kink at the junction."""
    o0, o1 = pts[0], pts[-1]
    if len(pts) > 2:
        pts = chaikin(pts, 2)
    pts = al.resample(pts, STEP)
    cum = al.cumulative(pts)
    total = cum[-1]
    d0 = (p0[0] - o0[0], p0[1] - o0[1])
    d1 = (p1[0] - o1[0], p1[1] - o1[1])
    out = []
    for q, c in zip(pts, cum):
        w0 = max(0.0, 1.0 - c / BLEND_M)
        w1 = max(0.0, 1.0 - (total - c) / BLEND_M)
        w0, w1 = w0 * w0 * (3 - 2 * w0), w1 * w1 * (3 - 2 * w1)
        out.append((q[0] + d0[0] * w0 + d1[0] * w1, q[1] + d0[1] * w0 + d1[1] * w1))
    out[0], out[-1] = p0, p1
    return out


def chaikin(pts, rounds):
    for _ in range(rounds):
        out = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            out.append((0.75 * a[0] + 0.25 * b[0], 0.75 * a[1] + 0.25 * b[1]))
            out.append((0.25 * a[0] + 0.75 * b[0], 0.25 * a[1] + 0.75 * b[1]))
        out.append(pts[-1])
        pts = out
    return pts


def find_structures(net, ways, chain_of_node, node_en, mid, mid_cum, nb_chain, sb_chain, cfg):
    def inside_pt(g):
        return inside(cfg, g["lat"], g["lon"])
    for chain, ch in (("nb", nb_chain), ("sb", sb_chain)):
        for w in ch:
            if w["tags"].get("bridge") not in ("yes", "viaduct"):
                continue
            ends = [node_en[w["nodes"][0]], node_en[w["nodes"][-1]]]
            if not all(inside_pt(p) for p in w["geometry"]):
                continue                                           # partly outside the window: not a structure of this map
            s = sorted(al.nearest(mid, p, mid_cum)[1] for p in ends)
            net.structures.append({"chain": chain, "s0": s[0], "s1": s[1], "way": w["id"], "layer": int(w["tags"].get("layer", "1"))})


def find_crossings(net, ways, ref, node_en, frame, cfg):
    """Places where a drivable way crosses an NH-48 way without sharing a node (an overpass or underpass)."""
    main = [w for w in ways.values() if w["tags"].get("ref") == ref]
    side = [w for w in ways.values() if w["tags"].get("highway") in DRIVABLE and w["tags"].get("ref") != ref]
    mid, mid_cum = net.mid, net.mid_cum

    def box(pts):
        return min(p[0] for p in pts), min(p[1] for p in pts), max(p[0] for p in pts), max(p[1] for p in pts)

    def apart(p, q):
        return p[2] < q[0] or q[2] < p[0] or p[3] < q[1] or q[3] < p[1]
    whole = box(mid)
    whole = (whole[0] - 900.0, whole[1] - 900.0, whole[2] + 900.0, whole[3] + 900.0)
    near_side = []
    for b in side:
        gb = [node_en[n] for n in b["nodes"]]
        if apart(box(gb), whole):
            continue
        # The short pilot looks at roads whose middle is within 800 m; on a long corridor a long road may cross far from its middle.
        if not cfg.get("long") and al.nearest(mid, gb[len(gb) // 2], mid_cum)[0] > 800:
            continue
        near_side.append((b, gb, box(gb)))
    for a in main:
        ga = [node_en[n] for n in a["nodes"]]
        if apart(box(ga), whole) or al.nearest(mid, ga[len(ga) // 2], mid_cum)[0] > 120:
            continue
        ba = box(ga)
        for b, gb, bb in near_side:
            if apart(ba, bb):
                continue
            for i in range(len(ga) - 1):
                for j in range(len(gb) - 1):
                    pt = al.intersection(ga[i], ga[i + 1], gb[j], gb[j + 1])
                    if pt:
                        _, s, _ = al.nearest(mid, pt, mid_cum)
                        net.crossings.append({"nh_way": a["id"], "other_way": b["id"], "point": pt, "station": s,
                                              "shared_node": bool(set(a["nodes"]) & set(b["nodes"])),
                                              "nh_bridge": a["tags"].get("bridge") == "yes", "other_layer": b["tags"].get("layer", "0"),
                                              "other_class": b["tags"].get("highway")})
