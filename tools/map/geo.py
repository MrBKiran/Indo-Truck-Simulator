"""Map projection and local frame for the offline map pipeline. Standard library only.

WGS84 <-> UTM (Kruger series, Karney 2011) for any zone, plus the one-way conversion into the game's
local frame:  x = east, y = up, z = -north  (Godot axes, design document section 39).

Nothing here is read by the game at run time; the compiler converts once and stores local metres.
Run the checks with:  python -I -m unittest discover -s tools/map   (from the project folder)
"""
import math

A = 6378137.0                    # WGS84 semi-major axis, m
F = 1.0 / 298.257223563          # WGS84 flattening
K0 = 0.9996
E0 = 500000.0

_n = F / (2.0 - F)
_A = A / (1.0 + _n) * (1.0 + _n ** 2 / 4.0 + _n ** 4 / 64.0)
_ALPHA = (
    _n / 2 - 2 * _n ** 2 / 3 + 5 * _n ** 3 / 16 + 41 * _n ** 4 / 180,
    13 * _n ** 2 / 48 - 3 * _n ** 3 / 5 + 557 * _n ** 4 / 1440,
    61 * _n ** 3 / 240 - 103 * _n ** 4 / 140,
    49561 * _n ** 4 / 161280,
)
_BETA = (
    _n / 2 - 2 * _n ** 2 / 3 + 37 * _n ** 3 / 96 - _n ** 4 / 360,
    _n ** 2 / 48 + _n ** 3 / 15 - 437 * _n ** 4 / 1440,
    17 * _n ** 3 / 480 - 37 * _n ** 4 / 840,
    4397 * _n ** 4 / 161280,
)
_DELTA = (
    2 * _n - 2 * _n ** 2 / 3 - 2 * _n ** 3 + 116 * _n ** 4 / 45,
    7 * _n ** 2 / 3 - 8 * _n ** 3 / 5 - 227 * _n ** 4 / 45,
    56 * _n ** 3 / 15 - 136 * _n ** 4 / 35,
    4279 * _n ** 4 / 630,
)


def utm_zone(lon_deg: float) -> int:
    return int(math.floor((lon_deg + 180.0) / 6.0)) + 1


def central_meridian(zone: int) -> float:
    return (zone - 1) * 6.0 - 180.0 + 3.0


def to_utm(lat_deg: float, lon_deg: float, zone: int):
    """Returns (easting, northing) in metres for the northern hemisphere."""
    phi = math.radians(lat_deg)
    lam = math.radians(lon_deg - central_meridian(zone))
    c = 2.0 * math.sqrt(_n) / (1.0 + _n)
    t = math.sinh(math.atanh(math.sin(phi)) - c * math.atanh(c * math.sin(phi)))
    xi_p = math.atan2(t, math.cos(lam))
    eta_p = math.atanh(math.sin(lam) / math.sqrt(1.0 + t * t))
    xi, eta = xi_p, eta_p
    for j, a in enumerate(_ALPHA, start=1):
        xi += a * math.sin(2 * j * xi_p) * math.cosh(2 * j * eta_p)
        eta += a * math.cos(2 * j * xi_p) * math.sinh(2 * j * eta_p)
    return E0 + K0 * _A * eta, K0 * _A * xi


def from_utm(easting: float, northing: float, zone: int):
    """Inverse of to_utm. Returns (lat_deg, lon_deg)."""
    xi = northing / (K0 * _A)
    eta = (easting - E0) / (K0 * _A)
    xi_p, eta_p = xi, eta
    for j, b in enumerate(_BETA, start=1):
        xi_p -= b * math.sin(2 * j * xi) * math.cosh(2 * j * eta)
        eta_p -= b * math.cos(2 * j * xi) * math.sinh(2 * j * eta)
    chi = math.asin(math.sin(xi_p) / math.cosh(eta_p))
    phi = chi
    for j, d in enumerate(_DELTA, start=1):
        phi += d * math.sin(2 * j * chi)
    lam = math.atan2(math.sinh(eta_p), math.cos(xi_p))
    return math.degrees(phi), central_meridian(zone) + math.degrees(lam)


class LocalFrame:
    """Local metres around a fixed UTM origin. x east, y up, z = -north (so -Z is north)."""

    def __init__(self, zone: int, origin_e: float, origin_n: float, origin_h: float = 0.0):
        self.zone = zone
        self.origin_e = float(origin_e)
        self.origin_n = float(origin_n)
        self.origin_h = float(origin_h)

    @classmethod
    def around(cls, lat_deg: float, lon_deg: float, origin_h: float = 0.0):
        """Origin snapped to whole metres so it can be stored exactly in the manifest."""
        zone = utm_zone(lon_deg)
        e, n = to_utm(lat_deg, lon_deg, zone)
        return cls(zone, round(e), round(n), origin_h)

    def to_local(self, lat_deg: float, lon_deg: float):
        e, n = to_utm(lat_deg, lon_deg, self.zone)
        return e - self.origin_e, -(n - self.origin_n)       # (x, z)

    def to_wgs84(self, x: float, z: float):
        return from_utm(self.origin_e + x, self.origin_n - z, self.zone)

    def describe(self) -> dict:
        return {
            "name": "WGS84 / UTM zone %dN" % self.zone,
            "epsg": 32600 + self.zone,
            "zone": self.zone,
            "origin_easting_m": self.origin_e,
            "origin_northing_m": self.origin_n,
            "origin_height_m": self.origin_h,
            "axes": "x = east, y = up, z = -north (Godot; -Z is north)",
            "units": "metres",
        }
