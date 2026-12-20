"""Stage 2b: things the game adds on top of the OpenStreetMap network. Pure functions on a `Net`.

Everything made here is marked `authored: True` and `fictional: True` in the output, so a reviewer can
always tell source geography from game invention (design document sections 10, 21 and 34):
  * two turn-around loops that close the ends of the pilot section,
  * one fictional dhaba beside the west service road, with an entry connector, a one-way aisle,
    four angled bays, one straight-through bay, an exit connector and a building.
"""
import math

import alignment as al
from osm_graph import make_edge, STEP


def find_edge(net, eid):
    for e in net.edges:
        if e["id"] == eid:
            return e
    raise KeyError(eid)


def split_edge(net, eid, station, node_id):
    """Cut edge `eid` at `station` metres from its start; returns the new node id. Both halves keep the tags."""
    e = find_edge(net, eid)
    pts = e["pts"]
    cum = al.cumulative(pts)
    station = min(max(station, 6.0), cum[-1] - 6.0)
    p, _ = al.point_at(pts, cum, station)
    first = [q for q, c in zip(pts, cum) if c < station - 1e-6] + [p]
    second = [p] + [q for q, c in zip(pts, cum) if c > station + 1e-6]
    net.nodes[node_id] = {"en": p, "osm": None, "kind": "authored"}
    a = dict(e)
    b = dict(e)
    a["id"], a["to"], a["pts"] = e["id"] + "a", node_id, first
    b["id"], b["from"], b["pts"] = e["id"] + "b", node_id, second
    i = net.edges.index(e)
    net.edges[i:i + 1] = [a, b]
    return node_id


def bezier(p0, p1, p2, p3, n=60):
    out = []
    for i in range(n + 1):
        t = i / n
        a, b, c, d = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t ** 3
        out.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0], a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return out


def u_turn(p0, t0, p3, t3, min_radius):
    """Loop from p0 (heading t0) round to p3 (heading t3, back the way we came).

    The two carriageways are only 15 to 20 m apart, closer than twice the truck's usable radius, so a direct
    U-turn is not drivable. The loop therefore runs straight on for `a` metres, turns right through 180 degrees
    on radius R (the wide way round, as left-hand traffic does at the end of a divided road), and eases back
    onto the other carriageway with an S-bend. Returns (points, smallest radius, (a, R))."""
    right = (t0[1], -t0[0])
    best = None
    for radius in (min_radius + 1.0, min_radius + 3.0, min_radius + 6.0, min_radius + 10.0):
        for a in range(40, 181, 10):
            start = (p0[0] + t0[0] * a, p0[1] + t0[1] * a)
            centre = (start[0] + right[0] * radius, start[1] + right[1] * radius)
            arc = []
            for i in range(0, 181, 5):
                th = math.radians(i)
                arc.append((centre[0] - right[0] * radius * math.cos(th) + t0[0] * radius * math.sin(th),
                            centre[1] - right[1] * radius * math.cos(th) + t0[1] * radius * math.sin(th)))
            end = arc[-1]
            back = (-t0[0], -t0[1])
            k = al.dist(end, p3) / 2.5
            ease = bezier(end, (end[0] + back[0] * k, end[1] + back[1] * k), (p3[0] - t3[0] * k, p3[1] - t3[1] * k), p3, 40)
            poly = al.resample([p0, start] + arc[1:] + ease[1:], STEP)
            r = al.min_radius(poly[1:-1])
            if r >= min_radius and (poly[-1][0] - p3[0]) ** 2 + (poly[-1][1] - p3[1]) ** 2 < 1e-6:
                if best is None or al.length(poly) < al.length(best[0]):
                    best = (poly, r, (a, radius))
        if best:
            return best
    raise SystemExit("no turn-around shape reaches the minimum radius %.1f m" % min_radius)


def add_turnarounds(net, cfg):
    """Closes both ends of the section so the pilot can be driven round and round, and a missed turn at either
    end has a legal way back. Returns a list of notes."""
    notes = []
    min_r = cfg["turnaround"]["min_radius_m"]
    pairs = (("turn_n", "nb_out", "sb_in"), ("turn_s", "sb_out", "nb_in"))
    for eid, a, b in pairs:
        ea = [e for e in net.edges if e["to"] == a][0]
        eb = [e for e in net.edges if e["from"] == b][0]
        p0, t0 = ea["pts"][-1], al.tangents(ea["pts"])[-1]
        p3, t3 = eb["pts"][0], al.tangents(eb["pts"])[0]
        pts, r, (run, rad) = u_turn(p0, t0, p3, t3, min_r)
        pts[0], pts[-1] = p0, p3
        net.edges.append(make_edge(eid, a, b, pts, kind="turnaround", chain=None, cls="turnaround", lanes=2, oneway=True,
                                   ref="", station=None, name="Pilot turn-around (fictional)", authored=True, fictional=True))
        notes.append("%s: loop of %.0f m, smallest radius %.1f m (limit %.1f), straight run %d m, arc radius %.0f m" % (eid, al.length(pts), r, min_r, run, rad))
    return notes


def frame_at(net, edge, point):
    """Origin on an edge, unit tangent oriented northward, and the west-pointing normal."""
    d, s, q = al.nearest(edge["pts"], point)
    cum = al.cumulative(edge["pts"])
    _, t = al.point_at(edge["pts"], cum, s)
    if t[1] < 0:
        t = (-t[0], -t[1])
    return s, q, t, al.left_normal(t), cum[-1]


def add_facility(net, cfg, frame):
    """The fictional dhaba. Geometry is laid out in a road-aligned frame (u north along the road, v west)."""
    fc = cfg["facility"]
    ax, az = frame.to_local(fc["anchor"]["lat"], fc["anchor"]["lon"])
    anchor = (ax, -az)
    cands = [e for e in net.edges if e["kind"] == "road" and not e["oneway"]]
    best = min(cands, key=lambda e: al.nearest(e["pts"], anchor)[0])
    s, q, U, V, total = frame_at(net, best, anchor)
    if V[0] > 0:
        raise SystemExit("facility frame points east; expected the west side of the road")
    # Positions of the entry and exit along the road, measured along +U from the anchor foot point.
    L = fc["length_m"]
    pts_along_edge_forward = al.tangents(best["pts"])[0]
    forward_is_north = pts_along_edge_forward[1] > 0
    du = 1.0 if forward_is_north else -1.0

    def P(u, v):
        return (q[0] + U[0] * u + V[0] * v, q[1] + U[1] * u + V[1] * v)

    s_in = s + du * 0.0
    s_out = s + du * L
    lo, hi = sorted((s_in, s_out))
    if lo < 15 or hi > total - 15:
        raise SystemExit("facility entry/exit fall too close to the ends of edge %s" % best["id"])
    base_id = best["id"]
    first_n, second_n = ("F1_in", "F1_out") if forward_is_north else ("F1_out", "F1_in")
    # split the road twice, southern cut first so the second station keeps its meaning
    s_lo_node, s_hi_node = (first_n, second_n)
    split_edge(net, base_id, lo, s_lo_node)
    # after the first split the second station lives on the "b" half; its distance is measured from the new node
    split_edge(net, base_id + "b", hi - lo, s_hi_node)
    node_in = "F1_in"
    node_out = "F1_out"
    aisle_v = fc["aisle_v_m"]

    lc = fc["connector_m"]
    entry = al.resample(bezier(P(0, 0), P(lc * 0.5, 0), P(lc * 0.5, aisle_v), P(lc, aisle_v)), STEP)
    aisle = al.resample([P(lc, aisle_v), P(L - lc, aisle_v)], STEP)
    exitc = al.resample(bezier(P(L - lc, aisle_v), P(L - lc * 0.5, aisle_v), P(L - lc * 0.5, 0), P(L, 0)), STEP)
    entry[0], entry[-1] = net.nodes[node_in]["en"], aisle[0]
    exitc[0], exitc[-1] = aisle[-1], net.nodes[node_out]["en"]
    for nm, pts in (("entry", entry), ("exit", exitc)):
        r = al.min_radius(pts)
        if r < fc["min_connector_radius_m"]:
            raise SystemExit("facility %s connector radius %.1f m is below %.1f m" % (nm, r, fc["min_connector_radius_m"]))
    net.nodes["F1_a0"] = {"en": aisle[0], "osm": None, "kind": "authored"}
    net.nodes["F1_a1"] = {"en": aisle[-1], "osm": None, "kind": "authored"}
    common = dict(chain=None, ref="", station=None, authored=True, fictional=True, oneway=True, lanes=2, cls="service")
    net.edges.append(make_edge("F1_entry", node_in, "F1_a0", entry, kind="access", name="Dhaba entry", **common))
    net.edges.append(make_edge("F1_aisle", "F1_a0", "F1_a1", aisle, kind="access", name="Dhaba aisle", **common))
    net.edges.append(make_edge("F1_exit", "F1_a1", node_out, exitc, kind="access", name="Dhaba exit", **common))

    # bays
    bays = []
    ang = math.radians(fc["bay_angle_deg"])
    d = (math.cos(ang), math.sin(ang))                       # stall axis in (u, v): forward and away from the aisle
    n = (-math.sin(ang), math.cos(ang))
    bw, bl = fc["bay_width_m"], fc["bay_length_m"]
    v0 = aisle_v + fc["aisle_width_m"] / 2.0 + 0.4
    for i in range(fc["angled_bays"]):
        su = fc["first_bay_u_m"] + i * fc["bay_pitch_m"]
        s0 = (su, v0)
        corners = [(s0[0] - n[0] * bw / 2, s0[1] - n[1] * bw / 2), (s0[0] + n[0] * bw / 2, s0[1] + n[1] * bw / 2)]
        corners += [(corners[1][0] + d[0] * bl, corners[1][1] + d[1] * bl), (corners[0][0] + d[0] * bl, corners[0][1] + d[1] * bl)]
        bays.append({"id": "F1_bay_a%d" % (i + 1), "kind": "angled", "poly_uv": corners,
                     "poly": [list(P(*c)) for c in corners], "yaw_uv": ang})
    tu0 = fc["through_bay_u_m"]
    tv1 = aisle_v - fc["aisle_width_m"] / 2.0 - 0.4
    tv0 = tv1 - fc["through_bay_width_m"]
    tcorners = [(tu0, tv0), (tu0, tv1), (tu0 + fc["through_bay_length_m"], tv1), (tu0 + fc["through_bay_length_m"], tv0)]
    bays.append({"id": "F1_bay_t1", "kind": "through", "poly_uv": tcorners, "poly": [list(P(*c)) for c in tcorners], "yaw_uv": 0.0})

    b = fc["building"]
    bu, bv = b["u_m"], b["v_m"]
    bcorners_uv = [(bu, bv), (bu + b["length_m"], bv), (bu + b["length_m"], bv + b["depth_m"]), (bu, bv + b["depth_m"])]
    apron_uv = [(fc["apron"]["u0_m"], fc["apron"]["v0_m"]), (fc["apron"]["u1_m"], fc["apron"]["v0_m"]),
                (fc["apron"]["u1_m"], fc["apron"]["v1_m"]), (fc["apron"]["u0_m"], fc["apron"]["v1_m"])]
    facility = {
        "id": "F1", "name": fc["name"], "type": "independent_dhaba", "fictional": True, "authored": True,
        "basis": "Position chosen from the OSM road geometry only; land use and ownership are unverified.",
        "frame_uv": {"origin": list(q), "U": list(U), "V": list(V)},
        "road_edge": base_id, "entry_node": node_in, "exit_node": node_out,
        "apron": [list(P(*c)) for c in apron_uv], "apron_uv": apron_uv,
        "bays": bays,
        "building": {"id": "F1_hall", "poly": [list(P(*c)) for c in bcorners_uv], "poly_uv": bcorners_uv,
                     "height_m": b["height_m"], "kind": "dhaba_hall"},
        "services": {"meal": {"price_paise": 12000, "minutes": 20}, "water": {"price_paise": 0, "minutes": 5}},
        "hours": "06:00-23:00",
        "length_m": L, "aisle_v_m": aisle_v,
        "sign_front": list(P(-24.0, 5.5)),
        "sign_front_face": list((-U[0], -U[1])),
        "min_connector_radius_m": round(min(al.min_radius(entry), al.min_radius(exitc)), 1),
    }
    return facility
