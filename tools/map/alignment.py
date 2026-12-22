"""2-D polyline geometry for the map compiler. Standard library only.

Points are (x, y) tuples in metres in a right-handed frame (x east, y north). The compiler converts to
the game's (x, z = -north) only when it writes output. Polylines are lists of points.
"""
import math


def dist(a, b):
    return math.hypot(b[0] - a[0], b[1] - a[1])


def cumulative(poly):
    out = [0.0]
    for a, b in zip(poly, poly[1:]):
        out.append(out[-1] + dist(a, b))
    return out


def length(poly):
    return cumulative(poly)[-1] if len(poly) > 1 else 0.0


def point_at(poly, cum, s):
    """Point at arclength s (clamped to the ends) and the unit tangent of that segment."""
    if s <= 0:
        s = 0.0
    if s >= cum[-1]:
        s = cum[-1]
    lo, hi = 0, len(cum) - 1
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if cum[mid] <= s:
            lo = mid
        else:
            hi = mid
    seg = cum[hi] - cum[lo]
    t = 0.0 if seg <= 0 else (s - cum[lo]) / seg
    a, b = poly[lo], poly[hi]
    p = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
    if seg <= 0:
        return p, (1.0, 0.0)
    return p, ((b[0] - a[0]) / seg, (b[1] - a[1]) / seg)


def resample(poly, step):
    """Points every `step` metres along the line, always keeping both ends."""
    cum = cumulative(poly)
    total = cum[-1]
    n = max(1, int(round(total / step)))
    return [point_at(poly, cum, total * i / n)[0] for i in range(n + 1)]


INDEX_FROM = 400                 # polylines at least this long get a spatial index (they must not be edited afterwards)
INDEX_BIN = 80.0
_indexed = {}


def _candidates(poly, p):
    """Segment numbers, in order, that can hold the point of a long polyline closest to p."""
    entry = _indexed.get(id(poly))
    if entry is None:
        cells = {}
        for i in range(len(poly) - 1):
            a, b = poly[i], poly[i + 1]
            for cx in range(int(math.floor(min(a[0], b[0]) / INDEX_BIN)), int(math.floor(max(a[0], b[0]) / INDEX_BIN)) + 1):
                for cy in range(int(math.floor(min(a[1], b[1]) / INDEX_BIN)), int(math.floor(max(a[1], b[1]) / INDEX_BIN)) + 1):
                    cells.setdefault((cx, cy), []).append(i)
        entry = (poly, cells)            # holding the list keeps its id from being reused
        _indexed[id(poly)] = entry
    cells = entry[1]
    cx, cy = int(math.floor(p[0] / INDEX_BIN)), int(math.floor(p[1] / INDEX_BIN))
    found, ring, last = set(), 0, None
    while last is None or ring <= last:
        for x in range(cx - ring, cx + ring + 1):
            step = 1 if abs(x - cx) == ring else max(2 * ring, 1)
            for y in range(cy - ring, cy + ring + 1, step):
                found.update(cells.get((x, y), ()))
        if found and last is None:       # a hit in ring r is at most (r + 1) * 1.42 bins away: look that far too
            last = int(math.ceil((ring + 1) * 1.4143)) + 1
        ring += 1
        if ring > 400:
            return range(len(poly) - 1)
    return sorted(found)


def nearest(poly, p, cum=None):
    """(distance, station, point) of the closest point of the polyline to p."""
    cum = cum or cumulative(poly)
    best = (1e18, 0.0, poly[0])
    for i in (_candidates(poly, p) if len(poly) >= INDEX_FROM else range(len(poly) - 1)):
        a, b = poly[i], poly[i + 1]
        dx, dy = b[0] - a[0], b[1] - a[1]
        l2 = dx * dx + dy * dy
        t = 0.0 if l2 == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l2))
        q = (a[0] + t * dx, a[1] + t * dy)
        d = dist(p, q)
        if d < best[0]:
            best = (d, cum[i] + t * math.sqrt(l2), q)
    return best


def moving_average(values, window):
    """Boxcar mean over `window` samples (odd), edges replicated."""
    window = max(1, window | 1)
    h = window // 2
    n = len(values)
    out = []
    pre = [0.0]
    for v in values:
        pre.append(pre[-1] + v)
    for i in range(n):
        lo, hi = i - h, i + h
        # replicate edge values for out-of-range indices
        total = pre[min(hi, n - 1) + 1] - pre[max(lo, 0)]
        if lo < 0:
            total += -lo * values[0]
        if hi > n - 1:
            total += (hi - n + 1) * values[-1]
        out.append(total / window)
    return out


def gaussian_smooth(poly, sigma_m, step):
    """Smooth a uniformly sampled polyline (spacing `step`); the two end points stay fixed."""
    k = max(1, int(round(3 * sigma_m / step)))
    w = [math.exp(-0.5 * (i * step / sigma_m) ** 2) for i in range(-k, k + 1)]
    n = len(poly)
    out = []
    for i in range(n):
        if i == 0 or i == n - 1:
            out.append(poly[i])
            continue
        sx = sy = sw = 0.0
        for j, wj in zip(range(i - k, i + k + 1), w):
            if j < 0 or j >= n:
                continue
            sx += poly[j][0] * wj
            sy += poly[j][1] * wj
            sw += wj
        out.append((sx / sw, sy / sw))
    return out


def tangents(poly):
    """Unit tangent at every vertex (central differences)."""
    out = []
    n = len(poly)
    for i in range(n):
        a, b = poly[max(i - 1, 0)], poly[min(i + 1, n - 1)]
        d = dist(a, b) or 1.0
        out.append(((b[0] - a[0]) / d, (b[1] - a[1]) / d))
    return out


def left_normal(t):
    return (-t[1], t[0])


def offset(poly, d):
    """Parallel line d metres to the LEFT of the direction of travel (negative = right)."""
    return [(p[0] + left_normal(t)[0] * d, p[1] + left_normal(t)[1] * d) for p, t in zip(poly, tangents(poly))]


def max_deviation(poly, reference):
    """Largest distance from any vertex of poly to the reference polyline."""
    cum = cumulative(reference)
    return max(nearest(reference, p, cum)[0] for p in poly)


def min_radius(poly):
    """Smallest circumscribed-circle radius over consecutive vertex triples (metres); inf for a straight line."""
    best = float("inf")
    for a, b, c in zip(poly, poly[1:], poly[2:]):
        ab, bc, ca = dist(a, b), dist(b, c), dist(c, a)
        area2 = abs((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]))
        if area2 > 1e-9:
            best = min(best, ab * bc * ca / (2.0 * area2))
    return best


def segments_cross(a, b, c, d):
    def cross(o, p, q):
        return (p[0] - o[0]) * (q[1] - o[1]) - (p[1] - o[1]) * (q[0] - o[0])
    return cross(c, d, a) * cross(c, d, b) < 0 and cross(a, b, c) * cross(a, b, d) < 0


def intersection(a, b, c, d):
    """Point where segments ab and cd cross, or None."""
    if not segments_cross(a, b, c, d):
        return None
    r = (b[0] - a[0], b[1] - a[1])
    s = (d[0] - c[0], d[1] - c[1])
    denom = r[0] * s[1] - r[1] * s[0]
    t = ((c[0] - a[0]) * s[1] - (c[1] - a[1]) * s[0]) / denom
    return (a[0] + t * r[0], a[1] + t * r[1])


class SegIndex:
    """Spatial hash of line segments so terrain vertices can find nearby roads quickly."""

    def __init__(self, bin_m=64.0):
        self.bin = bin_m
        self.cells = {}
        self.items = []

    def add(self, tag, a, b):
        idx = len(self.items)
        self.items.append((tag, a, b))
        x0, x1 = sorted((a[0], b[0]))
        y0, y1 = sorted((a[1], b[1]))
        for i in range(int(math.floor(x0 / self.bin)), int(math.floor(x1 / self.bin)) + 1):
            for j in range(int(math.floor(y0 / self.bin)), int(math.floor(y1 / self.bin)) + 1):
                self.cells.setdefault((i, j), []).append(idx)

    def near(self, p, radius):
        """Yield (tag, distance, station_fraction, point) for segments within radius of p."""
        seen = set()
        r = int(math.ceil(radius / self.bin))
        ci, cj = int(math.floor(p[0] / self.bin)), int(math.floor(p[1] / self.bin))
        for i in range(ci - r, ci + r + 1):
            for j in range(cj - r, cj + r + 1):
                for idx in self.cells.get((i, j), ()):
                    if idx in seen:
                        continue
                    seen.add(idx)
                    tag, a, b = self.items[idx]
                    dx, dy = b[0] - a[0], b[1] - a[1]
                    l2 = dx * dx + dy * dy
                    t = 0.0 if l2 == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l2))
                    q = (a[0] + t * dx, a[1] + t * dy)
                    d = dist(p, q)
                    if d <= radius:
                        yield tag, d, t, q
