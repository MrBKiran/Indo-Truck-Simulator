"""Stage 2c: terrain grid, road platforms (cut and fill) and scenery placement. Standard library only.

Everything here works in (E, N) metres, the compiler's right-handed local frame. The grid is stored south to
north; compile_corridor.py flips the rows when it writes the game's (x east, z south) layout.

Design rules (game rules, recorded in the manifest, not survey values):
  PLATFORM_DROP  the terrain sits this far below a road surface, so the strip never z-fights it
  BLEND_M        the verge slopes from the road edge back to the elevation model over this distance
"""
import math
import random

import alignment as al

PLATFORM_DROP = 0.35
BLEND_M = 14.0


def smoothstep(s):
    s = max(0.0, min(1.0, s))
    return s * s * (3.0 - 2.0 * s)


class Grid:
    """Regular height grid. Vertex (i, j) is at E = x0 + i*step, N = y0 + j*step. h is row major (j * nx + i)."""

    def __init__(self, x0, y0, step, nx, ny):
        self.x0, self.y0, self.step, self.nx, self.ny = x0, y0, step, nx, ny
        self.h = [0.0] * (nx * ny)

    def pos(self, i, j):
        return (self.x0 + i * self.step, self.y0 + j * self.step)

    def at(self, e, n):
        """Bilinear height; positions outside the grid are clamped to its border."""
        fx = (e - self.x0) / self.step
        fy = (n - self.y0) / self.step
        fx = min(max(fx, 0.0), self.nx - 1.0)
        fy = min(max(fy, 0.0), self.ny - 1.0)
        i, j = min(int(fx), self.nx - 2), min(int(fy), self.ny - 2)
        tx, ty = fx - i, fy - j
        h = self.h
        a = h[j * self.nx + i]
        b = h[j * self.nx + i + 1]
        c = h[(j + 1) * self.nx + i]
        d = h[(j + 1) * self.nx + i + 1]
        return (a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty


def box_blur(values, nx, ny, radius, passes):
    """Separable boxcar blur with replicated edges, `passes` times."""
    out = list(values)
    w = 2 * radius + 1
    for _ in range(passes):
        tmp = [0.0] * len(out)
        for j in range(ny):
            row = out[j * nx:(j + 1) * nx]
            pre = [0.0]
            for v in row:
                pre.append(pre[-1] + v)
            for i in range(nx):
                lo, hi = i - radius, i + radius
                total = pre[min(hi, nx - 1) + 1] - pre[max(lo, 0)]
                if lo < 0:
                    total += -lo * row[0]
                if hi > nx - 1:
                    total += (hi - nx + 1) * row[-1]
                tmp[j * nx + i] = total / w
        for i in range(nx):
            col = [tmp[j * nx + i] for j in range(ny)]
            pre = [0.0]
            for v in col:
                pre.append(pre[-1] + v)
            for j in range(ny):
                lo, hi = j - radius, j + radius
                total = pre[min(hi, ny - 1) + 1] - pre[max(lo, 0)]
                if lo < 0:
                    total += -lo * col[0]
                if hi > ny - 1:
                    total += (hi - ny + 1) * col[-1]
                out[j * nx + i] = total / w
    return out


def build_base(bounds, step, raw_fn, blur_cells=3, passes=2):
    """Elevation-model heights on the grid, smoothed so that canopy and noise do not become hills.
    bounds = (e_min, n_min, e_max, n_max), already snapped to multiples of `step`."""
    e0, n0, e1, n1 = bounds
    nx = int(round((e1 - e0) / step)) + 1
    ny = int(round((n1 - n0) / step)) + 1
    g = Grid(e0, n0, step, nx, ny)
    for j in range(ny):
        for i in range(nx):
            e, n = g.pos(i, j)
            g.h[j * nx + i] = raw_fn(e, n)
    g.h = box_blur(g.h, nx, ny, blur_cells, passes)
    return g


def point_in_poly(p, poly):
    inside = False
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        if (a[1] > p[1]) != (b[1] > p[1]):
            x = a[0] + (p[1] - a[1]) / (b[1] - a[1]) * (b[0] - a[0])
            if p[0] < x:
                inside = not inside
    return inside


def poly_distance(p, poly):
    """0 inside the polygon, otherwise the distance to its outline."""
    if point_in_poly(p, poly):
        return 0.0
    best = 1e18
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        dx, dy = b[0] - a[0], b[1] - a[1]
        l2 = dx * dx + dy * dy
        t = 0.0 if l2 == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l2))
        best = min(best, al.dist(p, (a[0] + t * dx, a[1] + t * dy)))
    return best


def index_roads(roads, bin_m=64.0):
    """roads: list of dicts with pts (E, N), h (heights), wl, wr (surface half widths), skip (set of segment indices)."""
    idx = al.SegIndex(bin_m)
    for ei, r in enumerate(roads):
        for si in range(len(r["pts"]) - 1):
            if si in r["skip"]:
                continue
            idx.add((ei, si), r["pts"][si], r["pts"][si + 1])
    return idx


def platform_at(p, roads, idx, reach):
    """(weight, target height) of the strongest road platform at p, or (0, 0)."""
    best_w, best_h = 0.0, 0.0
    for (ei, si), d, t, q in idx.near(p, reach):
        r = roads[ei]
        a, b = r["pts"][si], r["pts"][si + 1]
        cross = (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])
        half = r["wl"] if cross > 0 else r["wr"]
        w = smoothstep(1.0 - max(0.0, d - half) / BLEND_M)
        if w > best_w:
            best_w = w
            best_h = r["h"][si] * (1 - t) + r["h"][si + 1] * t - PLATFORM_DROP
    return best_w, best_h


def apply_platforms(base, roads, pads, keep=None):
    """Terrain = elevation model, pulled onto every road platform and facility pad. Returns a new Grid.
    keep: optional mask of the vertices a platform can reach; the others are copied unchanged."""
    g = Grid(base.x0, base.y0, base.step, base.nx if keep is None else 2, base.ny if keep is None else 2)
    g.nx, g.ny = base.nx, base.ny
    idx = index_roads(roads) if keep is None else index_roads(roads, 24.0)
    reach = max(max(r["wl"], r["wr"]) for r in roads) + BLEND_M
    boxes = [(min(q[0] for q in pad["poly"]) - BLEND_M, min(q[1] for q in pad["poly"]) - BLEND_M,
              max(q[0] for q in pad["poly"]) + BLEND_M, max(q[1] for q in pad["poly"]) + BLEND_M) for pad in pads]
    if keep is not None:
        g.h = base.h[:]
    for j in range(g.ny):
        row = range(g.nx) if keep is None else [i for i, k in enumerate(keep[j * g.nx:(j + 1) * g.nx]) if k]
        for i in row:
            b = base.h[j * g.nx + i]
            p = g.pos(i, j)
            w, h = platform_at(p, roads, idx, reach)
            for pad, bx in zip(pads, boxes):
                if not (bx[0] <= p[0] <= bx[2] and bx[1] <= p[1] <= bx[3]):
                    continue
                dpad = poly_distance(p, pad["poly"])
                wp = smoothstep(1.0 - dpad / BLEND_M)
                if wp > w:
                    w, h = wp, pad["h"] - PLATFORM_DROP
            g.h[j * g.nx + i] = b * (1.0 - w) + h * w
    return g


def _over(g, p):
    """Highest the drawn ground can be at p (either way of splitting its square), and the four vertices round p."""
    fx, fy = (p[0] - g.x0) / g.step, (p[1] - g.y0) / g.step
    i, j = min(max(int(fx), 0), g.nx - 2), min(max(int(fy), 0), g.ny - 2)
    u, v, k = fx - i, fy - j, j * g.nx + i
    a, b, c, d = g.h[k], g.h[k + 1], g.h[k + g.nx], g.h[k + g.nx + 1]
    one = a + (b - a) * u + (d - b) * v if u > v else a + (c - a) * v + (d - c) * u
    two = a + (b - a) * u + (c - a) * v if u + v < 1.0 else d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)
    return max(one, two), (k, k + 1, k + g.nx, k + g.nx + 1)


def clear_roads(g, roads, passes=12):
    """Lowers the ground (g, changed in place) wherever it would cover a road surface, for instance a service road at the
    foot of a high approach. What then stands above the land gets a retaining wall in the game. Returns (vertices, passes)."""
    spots = []
    for r in roads:
        pts, tan = r["pts"], al.tangents(r["pts"])
        for si in range(len(pts) - 1):
            if si in r["skip"]:
                continue
            (ax, ay), (bx, by), (t0, t1) = pts[si], pts[si + 1], (tan[si], tan[si + 1])
            for f in (0.0, 0.5):
                x, y, h = ax + (bx - ax) * f, ay + (by - ay) * f, r["h"][si] * (1 - f) + r["h"][si + 1] * f - 0.12
                tx, ty = t0[0] * (1 - f) + t1[0] * f, t0[1] * (1 - f) + t1[1] * f
                for w in (-r["wr"], -r["wr"] / 2.0, 0.0, r["wl"] / 2.0, r["wl"]):
                    spots.append(((x - ty * w, y + tx * w), h))
    moved = set()
    for n in range(passes):
        cut, left = {}, []
        for p, h in spots:
            top, corners = _over(g, p)
            if top > h + 0.005:
                left.append((p, h))
                for k in corners:
                    cut[k] = max(cut.get(k, 0.0), top - h)
        if not cut:
            return len(moved), n
        for k, c in cut.items():
            g.h[k] -= c
        moved.update(cut)
        spots = left
    return len(moved), passes


def place_trees(seed, bounds, grid, roads, pads, blocks, spacing=26.0, clear_m=7.0, limit=20000):
    """Deterministic scatter of trees on a jittered grid. blocks: polygons that must stay clear.
    Returns [E, height, N, scale, variant] rows."""
    rng = random.Random(seed)
    idx = index_roads(roads)
    e0, n0, e1, n1 = bounds
    out = []
    e = e0
    while e < e1:
        n = n0
        while n < n1:
            p = (e + rng.uniform(-0.45, 0.45) * spacing, n + rng.uniform(-0.45, 0.45) * spacing)
            keep = rng.random()
            n += spacing
            patch = math.sin(p[0] * 0.011 + 1.3) * math.sin(p[1] * 0.0093 + 0.4)       # clumps and open fields
            if keep > 0.78 + 0.32 * patch:
                continue
            ok = True
            for (ei, si), d, t, q in idx.near(p, 30.0):
                r = roads[ei]
                if d < max(r["wl"], r["wr"]) + clear_m:
                    ok = False
                    break
            if not ok:
                continue
            if any(poly_distance(p, pad["poly"]) < 10.0 for pad in pads):
                continue
            if any(poly_distance(p, poly) < 8.0 for poly in blocks):
                continue
            out.append([round(p[0], 1), round(grid.at(p[0], p[1]), 2), round(p[1], 1), round(rng.uniform(0.8, 1.45), 2), rng.randrange(3)])
            if len(out) >= limit:
                return out
        e += spacing
    return out
