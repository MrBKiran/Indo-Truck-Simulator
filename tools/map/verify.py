"""Stage 2d: measured checks on a compiled corridor. Standard library only.

Every check returns {"id", "title", "status", "detail", "values"} where status is
  pass    measured and inside the stated limit
  fail    measured and outside the limit (the compiler exits non-zero)
  review  cannot be measured from the data we hold; a person who knows the road must look
The report never says a route "is accurate": it says what was measured against what, and what was not.
"""
import math

import alignment as al
import terrain


def check(cid, title, ok, detail, **values):
    return {"id": cid, "title": title, "status": "pass" if ok else "fail", "detail": detail, "values": values}


def review(cid, title, detail, **values):
    return {"id": cid, "title": title, "status": "review", "detail": detail, "values": values}


def reachable(edges, start):
    adj = {}
    for e in edges:
        adj.setdefault(e["from"], []).append(e["to"])
        if not e["oneway"]:
            adj.setdefault(e["to"], []).append(e["from"])
    seen, todo = {start}, [start]
    while todo:
        n = todo.pop()
        for m in adj.get(n, ()):
            if m not in seen:
                seen.add(m)
                todo.append(m)
    return seen


def edge_max_grade(e, window=10.0):
    pts = [(e["pts"][i], -e["pts"][i + 2]) for i in range(0, len(e["pts"]), 3)]
    hs = [e["pts"][i + 1] for i in range(0, len(e["pts"]), 3)]
    cum = al.cumulative(pts)
    worst, j = 0.0, 0
    for i in range(len(hs)):
        while j < len(hs) - 1 and cum[j] - cum[i] < window:
            j += 1
        if cum[j] - cum[i] >= window * 0.5:
            worst = max(worst, abs(hs[j] - hs[i]) / (cum[j] - cum[i]))
    return worst


def run_all(out, ctx, prov, digests):
    net, doc, tile, cfg = ctx["net"], ctx["doc"], ctx["tile"], ctx["cfg"]
    frame = ctx["frame"]
    rules = cfg["rules"]
    checks = []

    # --- provenance
    checks.append(check("source_digests", "Raw files match the digests recorded when they were downloaded",
                        digests["osm"] == prov["osm"]["sha256"] and digests["dem"] == prov["dem"]["sha256"],
                        "OSM %s...  DEM %s..." % (digests["osm"][:12], digests["dem"][:12])))

    # --- relation membership
    members = set()
    rel_ids = []
    for el in doc["elements"]:
        if el["type"] == "relation" and el.get("tags", {}).get("ref") == "48" and el["tags"].get("network") == "IN:NH":
            rel_ids.append(el["id"])
            members.update(m["ref"] for m in el.get("members", []) if m["type"] == "way")
    used = [w["id"] for ch in net.chain_ways.values() for w in ch]
    inside = [w for w in used if w in members]
    checks.append(check("relation_membership", "Carriageway ways are members of the OSM route relation ref=48 (network IN:NH)",
                        bool(rel_ids) and len(inside) == len(used),
                        "%d of %d ways in relation(s) %s" % (len(inside), len(used), rel_ids), relations=rel_ids, ways=len(used)))

    # --- left-hand traffic, measured on the raw OSM trace (not on the regularised one)
    nb, sb = net.nb_osm, net.sb_osm
    sbc = al.cumulative(sb)
    nbt = al.tangents(nb)
    left, total = 0, 0
    for i in range(2, len(nb) - 2, 3):
        d, s, q = al.nearest(sb, nb[i], sbc)
        if d > 60:
            continue
        cross = nbt[i][0] * (q[1] - nb[i][1]) - nbt[i][1] * (q[0] - nb[i][0])      # > 0: sb lies to the left of nb
        total += 1
        left += 1 if cross < 0 else 0
    checks.append(check("left_hand_traffic", "North-bound carriageway lies on the left of the pair (left-hand traffic)",
                        total >= 10 and left == total, "%d of %d samples" % (left, total), samples=total))

    # --- plan geometry
    dev_nb = al.max_deviation(net.nb, net.nb_osm)
    dev_sb = al.max_deviation(net.sb, net.sb_osm)
    checks.append(check("plan_deviation", "Re-laid carriageways stay close to the raw OSM trace",
                        max(dev_nb, dev_sb) <= 6.0, "max %.1f m north-bound, %.1f m south-bound (game tolerance 6 m)" % (dev_nb, dev_sb),
                        nb=round(dev_nb, 2), sb=round(dev_sb, 2)))
    sp = net.spacing
    checks.append(check("median_gap", "Median is at least 3 m wide everywhere", min(sp) - 12.0 >= 3.0 - 1e-6,
                        "carriageway spacing %.1f to %.1f m (raw OSM %.1f to %.1f m)" % (min(sp), max(sp), min(net.raw_spacing), max(net.raw_spacing))))
    rmin = al.min_radius(net.mid)
    checks.append(check("mainline_radius", "Midline curvature is gentle", rmin >= 200.0, "smallest radius %.0f m (limit 200 m)" % rmin, radius_m=round(rmin, 1)))

    # --- elevation
    w = cfg["window"]
    voids = tile.count_voids(w["lat_min"], w["lat_max"], w["lon_min"], w["lon_max"])
    hs = [h for e in out["edges"] for h in e["pts"][1::3]]
    checks.append(check("dem_voids", "Elevation tile has no voids in the window", voids == 0, "%d void samples" % voids, voids=voids))
    checks.append(check("dem_range", "Road heights are in a plausible range for this area", 560.0 < min(hs) and max(hs) < 800.0,
                        "%.1f to %.1f m above sea level (smoothed SRTM plus bridge lifts)" % (min(hs), max(hs))))
    worst_main = max(edge_max_grade(e) for e in out["edges"] if e["kind"] == "carriageway")
    worst_other, worst_id = 0.0, ""
    for e in out["edges"]:
        if e["kind"] != "carriageway":
            g = edge_max_grade(e)
            if g > worst_other:
                worst_other, worst_id = g, e["id"]
    checks.append(check("grade_main", "Main carriageway grade is within the game limit", worst_main <= rules["max_grade_main"],
                        "steepest %.2f%% over 10 m (limit %.1f%%)" % (worst_main * 100, rules["max_grade_main"] * 100), grade=round(worst_main, 4)))
    checks.append(check("grade_side", "Side roads and ramps are drivable by a loaded truck", worst_other <= 0.08,
                        "steepest %.2f%% on %s (limit 8%%)" % (worst_other * 100, worst_id), grade=round(worst_other, 4), edge=worst_id))
    checks.append(review("grade_realism", "Real gradients",
                         ("Road heights are smoothed SRTM, not survey." if cfg.get("long") else "This pilot is nearly flat (the elevation model gives a few metres of relief), so it exercises bridge lifts but not real climbing. Road heights are smoothed SRTM, not survey.")))

    # --- clearances at overpasses
    prof = ctx["prof"]
    ds = net.mid_cum[-1] / (len(prof) - 1)
    ok_all, rows = True, []
    for g in ctx["lifts"]:
        deck_top = prof[min(len(prof) - 1, int(round(g["station"] / ds)))]
        clear = deck_top - rules["deck_m"] - g["cross_ground"]
        rows.append({"station": round(g["station"]), "clearance_m": round(clear, 2), "class": g["class"]})
        ok_all = ok_all and clear >= rules["clearance_m"] - 0.3
    checks.append(check("overpass_clearance", "Every NH-48 bridge clears the road beneath it", ok_all and bool(rows),
                        "; ".join("st %d: %.1f m (%s)" % (r["station"], r["clearance_m"], r["class"]) for r in rows) + "  (design %.1f m)" % rules["clearance_m"], rows=rows))

    if cfg.get("long"):
        low, where = 1e9, ""
        for c in net.crossings:
            if c["shared_node"] or not c["nh_bridge"]:
                continue
            for e in out["edges"]:
                if e["kind"] == "carriageway" or c["other_way"] not in e["osm_ways"]:
                    continue
                line = [(e["pts"][i], -e["pts"][i + 2]) for i in range(0, len(e["pts"]), 3)]
                d, s, _ = al.nearest(line, c["point"])
                if d < 3.0:
                    cum = al.cumulative(line)
                    k = min(range(len(cum)), key=lambda i: abs(cum[i] - s))
                    room = prof[min(len(prof) - 1, int(round(c["station"] / ds)))] - rules["deck_m"] - e["pts"][3 * k + 1]
                    if room < low:
                        low, where = room, "%s at station %d" % (e["id"], c["station"])
        checks.append(check("underpass_clearance", "The road built under each NH-48 bridge has room for a truck", low >= 5.0,
                            "least room %.2f m (%s); the game's tallest truck is 4.0 m" % (low, where), room=round(low, 2)))

    # --- graph
    edges = out["edges"]
    nodes = out["nodes"]
    ids = [e["id"] for e in edges]
    bad_ends = [e["id"] for e in edges if e["from"] not in nodes or e["to"] not in nodes]
    short = [e["id"] for e in edges if len(e["pts"]) < 6 or al.length([(e["pts"][i], e["pts"][i + 2]) for i in range(0, len(e["pts"]), 3)]) < 5.0]
    checks.append(check("graph_integrity", "Edge ids are unique, every end node exists, no edge is shorter than 5 m",
                        len(ids) == len(set(ids)) and not bad_ends and not short, "%d edges, %d nodes; bad ends %s; too short %s" % (len(edges), len(nodes), bad_ends, short)))
    seen = reachable(edges, "nb_in")
    must = ["nb_out", "sb_in", "sb_out", "F1_in", "F1_out"]
    missing = [m for m in must if m not in seen]
    checks.append(check("graph_reach", "From the south entrance a driver can legally reach both ends, the dhaba and the other carriageway",
                        not missing, "unreachable: %s" % missing))
    sb_seen = reachable(edges, "sb_in")
    checks.append(check("graph_reach_sb", "Driving the other way, the dhaba and the south-bound exit are reachable too",
                        "F1_in" in sb_seen and "sb_out" in sb_seen, "from sb_in reaches %d nodes" % len(sb_seen)))
    carriage_nodes = {n for e in edges if e["kind"] == "carriageway" for n in (e["from"], e["to"])}
    shared = []
    for c in net.crossings:
        if c["shared_node"] or not c["nh_bridge"]:
            continue
        for e in edges:
            if c["other_way"] in e["osm_ways"] and (e["from"] in carriage_nodes or e["to"] in carriage_nodes):
                shared.append((c["other_way"], e["id"]))
    checks.append(check("grade_separation", "A road that crosses under an NH-48 bridge is not connected to it", not shared,
                        "%d crossing roads checked, %d connections found" % (len({c["other_way"] for c in net.crossings if not c["shared_node"] and c["nh_bridge"]}), len(shared))))
    direct = [e["id"] for e in edges if e["kind"] != "carriageway" and e["from"] in carriage_nodes and e["to"] in carriage_nodes
              and {edge_chain(edges, e["from"]), edge_chain(edges, e["to"])} == {"nb", "sb"}]
    checks.append(check("no_median_jump", "No edge links the two carriageways except the declared turn-arounds", all(d.startswith("turn_") for d in direct), "found %s" % direct))
    checks.append(review("orphan_ends", "Roads cut by the corridor boundary",
                         "%d road ends leave the compiled area or stop in the source data; each is closed with a barrier in the game: %s" % (
                             len(out["closures"]), ", ".join(c["node"] for c in out["closures"])), count=len(out["closures"])))

    # --- facility
    f = out["facility"]
    bays = f["bays"]
    fac_edges = [e for e in edges if e["id"].startswith("F1_")]
    rmin_f = f["min_connector_radius_m"]
    checks.append(check("facility_curves", "Dhaba entry and exit curves can be driven by the game truck", rmin_f >= cfg["facility"]["min_connector_radius_m"],
                        "smallest connector radius %.1f m (truck turns in about 8 m, limit %.1f m)" % (rmin_f, cfg["facility"]["min_connector_radius_m"]), radius_m=rmin_f))
    polys = [b["poly"] for b in bays] + [f["building"]["poly"]]
    overlap = False
    for i, a in enumerate(polys):
        for j, b in enumerate(polys):
            if i < j and any(terrain.point_in_poly((p[0], -p[1]), [(q[0], -q[1]) for q in b]) for p in a):
                overlap = True
    checks.append(check("facility_layout", "Bays and the building do not overlap each other", not overlap, "%d bays, 1 building" % len(bays)))
    nearest_other = 1e9
    for pl in polys:
        for p in pl:
            for e in edges:
                if e["id"].startswith("F1_") or e["kind"] == "carriageway":
                    continue
                pts = [(e["pts"][i], e["pts"][i + 2]) for i in range(0, len(e["pts"]), 3)]
                d = al.nearest(pts, (p[0], p[1]))[0]
                nearest_other = min(nearest_other, d - max(e["wl"], e["wr"]))
    checks.append(check("facility_clear", "Facility stays clear of other roads", nearest_other >= 2.0, "closest approach to another road's surface %.1f m" % nearest_other))
    checks.append(review("facility_site", "Dhaba site",
                         "Chosen from road geometry only. The OSM extract holds no buildings or land-use polygons for this site, so what really stands there is unknown. The dhaba, its name and layout are fictional."))

    # --- scenery
    idx = terrain.index_roads(ctx["roads"])
    close = 0
    for t in ctx["trees"]:
        p = (t[0], -t[2])
        for (ei, si), d, tt, q in idx.near(p, 20.0):
            if d < max(ctx["roads"][ei]["wl"], ctx["roads"][ei]["wr"]):
                close += 1
                break
    on = [i for i, q in enumerate(out["poles"]) if ctx["gap"]((q[0], -q[2])) < 1.0]
    checks.append(check("poles_off_road", "No electricity pole stands on a road or at its edge", not on, "%d poles, %d too near a road" % (len(out["poles"]), len(on))))
    on = [s["id"] for s in out["signs"] if ctx["gap"]((s["pos"][0], -s["pos"][2])) < 0.9]
    checks.append(check("signs_off_road", "No sign stands on a road", not on, "%d signs, on a road: %s" % (len(out["signs"]), ", ".join(on) or "none")))
    checks.append(check("trees_off_road", "No tree stands on a road surface", close == 0, "%d trees, %d on a road" % (len(ctx["trees"]), close)))

    # --- cross-checks against the design document and the data
    sira = None
    for el in doc["elements"]:
        if el["type"] == "node" and el.get("tags", {}).get("place") in ("town", "city") and el["tags"].get("name") == "Sira":
            sira = el
    if cfg.get("long"):
        import long_corridor as lc
        at = {}
        for s in lc.places(doc, frame):
            if s["name"] in cfg["landmarks"]:
                at[s["name"]] = al.nearest(net.mid, s["en"], net.mid_cum)[1]
        st = [at.get(n, -1.0) for n in cfg["landmarks"]]
        checks.append(check("landmark_order", "Places come in the order of the map: " + ", ".join(cfg["landmarks"]), min(st) >= 0 and st == sorted(st),
                            "; ".join("%s at %.1f km" % (n, s / 1000.0) for n, s in zip(cfg["landmarks"], st))))
        idx2 = terrain.index_roads(ctx["roads"])
        hit = 0
        for b in out["buildings"]:
            c = (b["centre"][0], -b["centre"][1])
            if any(d < max(ctx["roads"][ei]["wl"], ctx["roads"][ei]["wr"]) + min(b["half"]) for (ei, si), d, tt, q in idx2.near(c, 30.0)):
                hit += 1
        checks.append(check("buildings_off_road", "No building stands on a road", hit == 0, "%d buildings, %d on a road" % (len(out["buildings"]), hit)))
        guess = [n for n in out["notes"] if n.startswith("assumed an underpass")]
        checks.append(review("assumed_underpasses", "Crossings without a bridge tag", "; ".join(guess) or "none"))
        checks.append(review("settlements", "Houses and shops", "Invented rows along mapped streets near mapped place names. The extract holds no buildings, so none of them is a real one."))
    elif sira:
        x, z = frame.to_local(sira["lat"], sira["lon"])
        n_end = net.mid[-1]
        d_end = al.dist((x, -z), n_end)
        north = (-z) > n_end[1]
        checks.append(check("landmark_order", "Sira lies beyond the section's north end (document order Tumakuru, Sira, Hiriyur, Chitradurga)", north,
                            "Sira town node is %.1f km from the north end, %s of it" % (d_end / 1000.0, "north" if north else "south"), km=round(d_end / 1000.0, 2)))
    else:
        checks.append(review("landmark_order", "Sira place node", "not found in the extract"))
    checks.append(review("chainage", "Kilometre posts and chainage",
                         "Not in the extract. The compiler cannot verify distances along NH 48, so none are shown on signs except exit distances measured on this map."))
    checks.append(review("tolls", "Toll plazas", "The OSM extract has no toll plaza or toll gantry inside the window, so none is modelled here."))
    checks.append(review("cross_section", "Cross sections, lane markings and sign designs",
                         "Lane count comes from the OSM lanes tag; widths, shoulders, marking colours, sign shapes and the 80 km/h limit are game design values. Local review needed before any claim of match."))
    return checks


def edge_chain(edges, node):
    for e in edges:
        if e["kind"] == "carriageway" and node in (e["from"], e["to"]):
            return e["chain"]
    return ""


def format_report(checks, cfg, out):
    lines = ["Verification report: %s (revision %s)" % (cfg["title"], cfg["revision"]), ""]
    tag = {"pass": "PASS  ", "fail": "FAIL  ", "review": "REVIEW"}
    for c in checks:
        lines.append("[%s] %s" % (tag[c["status"]], c["title"]))
        lines.append("         %s" % c["detail"])
    n = {s: sum(1 for c in checks if c["status"] == s) for s in ("pass", "fail", "review")}
    lines += ["", "%d passed, %d failed, %d need a human review." % (n["pass"], n["fail"], n["review"]),
              "Passing here means the numbers above are inside their limits. It does not mean the road matches the real one."]
    return "\n".join(lines)
