"""Stage 2a: vertical profiles. Pure functions; no file output.

Road heights are NOT raw elevation-model heights. SRTM is a radar surface (canopy, buildings, embankments),
so the main carriageway follows a smoothed ground profile, is lifted where it must clear a crossing road,
and is then grade-limited (design document section 12, "Terrain" and "Preserve the driving grade").

Design rules used here (game rules, not surveyed values; recorded in the verification report):
  CLEARANCE_M    5.5   free height under a bridge for a truck
  DECK_M         1.3   structure depth
  MAX_GRADE_MAIN 0.035 steepest main-carriageway grade
"""
import math

import alignment as al

CLEARANCE_M = 5.5
DECK_M = 1.3
MAX_GRADE_MAIN = 0.033        # a little under the 3.5% acceptance limit, because the carriageway vertices are not on the midline's 5 m stations
MAX_GRADE_SIDE = 0.08
STEP = 5.0


def limit_grade(h, max_grade, step=STEP):
    """Forward and backward pass so that no step is steeper than max_grade. Lowers peaks, fills dips."""
    out = list(h)
    dmax = max_grade * step
    for _ in range(3):
        for i in range(1, len(out)):
            out[i] = min(max(out[i], out[i - 1] - dmax), out[i - 1] + dmax)
        for i in range(len(out) - 2, -1, -1):
            out[i] = min(max(out[i], out[i + 1] - dmax), out[i + 1] + dmax)
    return out


def bump(u):
    """Smooth 0..1 weight: 1 at u = 0, 0 for u >= 1."""
    u = min(1.0, abs(u))
    return 0.5 * (1.0 + math.cos(math.pi * u))


def main_profile(net, ground_fn, lifts):
    """Heights along the midline (one per vertex).

    ground_fn(E, N) -> metres; lifts: list of (station, required_top_height) for crossings the deck must clear.
    Returns (heights, info) where info records every lift applied.
    """
    raw = [ground_fn(p[0], p[1]) for p in net.mid]
    h = al.moving_average(al.moving_average(raw, 41), 41)           # about 400 m of smoothing in total
    info = []
    bumps = []
    n = len(net.mid)
    ds = net.mid_cum[-1] / (n - 1)
    for s, need in lifts:
        i = min(n - 1, max(0, int(round(s / ds))))
        delta = max(0.0, need - h[i])
        length = max(250.0, 55.0 * delta)
        info.append({"station": round(s, 1), "required_top": round(need, 2), "ground_profile": round(h[i], 2),
                     "lift_m": round(delta, 2), "bump_length_m": round(length, 0)})
        bumps.append((s, delta, length))
    lifted = []
    for i in range(n):
        s = i * ds
        extra = max([d * bump((s - s0) / ln) for s0, d, ln in bumps] or [0.0])
        lifted.append(h[i] + extra)
    lifted = limit_grade(lifted, MAX_GRADE_MAIN, ds)
    return lifted, info


def grade_stats(h, step=STEP):
    gr = [abs(b - a) / step for a, b in zip(h, h[1:])]
    return {"max": max(gr) if gr else 0.0, "mean": sum(gr) / len(gr) if gr else 0.0}


def side_profile(pts_en, ground_fn, h_from, h_to, skip_ranges=()):
    """Height for each vertex of a side road: smoothed ground, pinned exactly to the heights of its end nodes.

    skip_ranges: station ranges (m) where ground samples are unreliable (under a bridge); they are bridged by
    straight interpolation between the samples on either side."""
    cum = al.cumulative(pts_en)
    raw = [ground_fn(p[0], p[1]) for p in pts_en]
    for s0, s1 in skip_ranges:
        idx = [i for i, c in enumerate(cum) if s0 <= c <= s1]
        if idx and idx[0] > 0 and idx[-1] < len(raw) - 1:
            a, b = idx[0] - 1, idx[-1] + 1
            for i in idx:
                t = (cum[i] - cum[a]) / max(cum[b] - cum[a], 1e-6)
                raw[i] = raw[a] + (raw[b] - raw[a]) * t
    sm = al.moving_average(raw, 13)
    total = cum[-1]
    blend = min(120.0, total / 2.0)
    out = []
    r0, r1 = h_from - sm[0], h_to - sm[-1]
    for c, v in zip(cum, sm):
        w0 = max(0.0, 1.0 - c / blend) if blend > 0 else 0.0
        w1 = max(0.0, 1.0 - (total - c) / blend) if blend > 0 else 0.0
        out.append(v + r0 * w0 + r1 * w1)
    out[0], out[-1] = h_from, h_to
    return out


def required_top(cross_ground):
    """Height the deck top must reach to clear a crossing road whose surface is at cross_ground."""
    return cross_ground + CLEARANCE_M + DECK_M
