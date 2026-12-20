"""Synthetic acceptance examples for the report. Python 3.10+, standard library only.
Run with python acceptance.py. No network, engine, real tariffs or OSM data.
"""
from dataclasses import dataclass, asdict
from fractions import Fraction as Q
import calendar
import json
import random
import unittest

# Average rainy-day counts at IMD Chitradurga, reference W02.
RAIN_DAYS = (0.2, 0.4, 0.6, 2.9, 4.5, 5.5, 8.6, 8.8, 6.6, 7.6, 2.7, 0.8)

def month_sample(year, month, seed, a=0.55):
    """Separate, stationary samples for checking one month, not a full forecast."""
    days = calendar.monthrange(year, month)[1]
    p = RAIN_DAYS[month - 1] / days
    if p in (0, 1):
        return [bool(p)] * days
    if not (max(0, 2 - 1 / p) <= a < 1):
        raise ValueError("persistence would produce an invalid probability")
    b = p * (1 - a) / (1 - p)
    rng = random.Random(seed)
    out = [rng.random() < p]
    for day in range(1, days):
        out.append(rng.random() < (a if out[-1] else b))
    return out

def axles(cargo_kg, distance_mm):
    """Only the example two-axle rigid. Distance is behind the front axle."""
    if cargo_kg < 0 or not 0 <= distance_mm <= 5000:
        raise ValueError("outside the test deck")
    extra_rear = Q(cargo_kg * distance_mm, 5000)
    front, rear = 3400 + cargo_kg - extra_rear, 4100 + extra_rear
    return front, rear, front <= 7500 and rear <= 11000 and front + rear <= 18500

def trip_minutes(segments, stopped_min=0):
    """Each segment is (driven km, scale multiplier, constant speed in km/h)."""
    moving = world = represented = 0
    for km, multiplier, speed in segments:
        if km < 0 or multiplier < 1 or speed <= 0:
            raise ValueError("invalid travel input")
        dt = Q(60 * km, speed)
        moving += dt
        world += dt * multiplier
        represented += km * multiplier
    return moving, world + stopped_min, represented

@dataclass(frozen=True)
class Gate:
    to: str
    clearance_mm: int
    through: bool = True

def reachable(graph, start, target, height_mm):
    """Tiny directed reachability fixture only. No claim of general truck routing."""
    stack, seen = [start], set()
    while stack:
        here = stack.pop()
        if here == target:
            return True
        if here in seen:
            continue
        seen.add(here)
        for g in graph.get(here, ()):
            if g.through and g.clearance_mm >= height_mm:
                stack.append(g.to)
    return False

@dataclass
class Job:
    state: str
    entries: dict

    def post(self, key, account, paise):
        new = [account, paise]
        if key in self.entries:
            if self.entries[key] != new:
                raise ValueError("event ID reused with different data")
            return False
        self.entries[key] = new
        return True

    def settle(self, owner=True):
        if self.state not in ("delivered", "settled"):
            raise ValueError("missing delivery proof")
        created = self.post("J01/payment", "owner" if owner else "driver",
                            800000 if owner else 90000)
        self.state = "settled"
        return created

    def net(self, account):
        return sum(amount for who, amount in self.entries.values() if who == account)

def leg_paise(gross_rupees, km_per_l, meal_rupees=0):
    """Example represents operating contribution, not cash flow."""
    fuel = Q(120 * 90, km_per_l)
    return round(100 * (gross_rupees - fuel - 180 - 220 - 120 * 3 - meal_rupees))

class Acceptance(unittest.TestCase):
    def test_axles(self):
        self.assertEqual(axles(8000, 3500), (5800, 9700, True))
        self.assertEqual(axles(8000, 4500), (4200, 11300, False))
        self.assertFalse(axles(12000, 2500)[2])

    def test_clock(self):
        self.assertEqual(trip_minutes([(12,1,60), (18,6,60)], 20), (30,140,120))
        self.assertEqual(trip_minutes([(12,1,45), (18,6,60)]), (34,124,120))

    def test_directed_clearance(self):
        # Two unusable shortcuts. The destination-only road is an intermediate link.
        g = {"A":[Gate("B",3500), Gate("X",4500,False)], "X":[Gate("B",4500)]}
        self.assertFalse(reachable(g, "A", "B", 3600))
        g["A"].append(Gate("D",4400))
        g["D"] = [Gate("B",4000)]
        self.assertTrue(reachable(g, "A", "B", 3600))
        self.assertFalse(reachable(g, "B", "A", 3600))

    def test_receipt_and_restart(self):
        j = Job("in_transit", {})
        self.assertTrue(j.post("J01/K1/01", "owner", -18000))
        j = Job(**json.loads(json.dumps(asdict(j))))
        self.assertFalse(j.post("J01/K1/01", "owner", -18000))
        self.assertEqual(j.net("owner"), -18000)
        with self.assertRaises(ValueError):
            j.post("J01/K1/01", "owner", -19000)
        self.assertTrue(j.post("J02/K1/02", "owner", -18000))
        self.assertEqual(j.net("owner"), -36000)

    def test_payer_and_settlement(self):
        j = Job("loaded", {})
        with self.assertRaises(ValueError):
            j.settle(False)
        j.post("J01/K1/01", "employer", -18000)
        j.state = "delivered"
        self.assertTrue(j.settle(False))
        self.assertFalse(j.settle(False))
        self.assertEqual(j.net("driver"), 90000)
        self.assertEqual(j.net("employer"), -18000)
        with self.assertRaises(ValueError):
            j.settle(True)

    def test_owner(self):
        out = leg_paise(8000, 4, 120)
        self.assertEqual(out, 442000)
        self.assertEqual(out + leg_paise(0, 5), 150000)
        self.assertEqual(out + leg_paise(6500, 4), 746000)

    def test_weather(self):
        self.assertEqual(month_sample(2026,7,123), month_sample(2026,7,123))
        self.assertEqual(len(month_sample(2028,2,42)), 29)
        for month in (7,10):
            mean = sum(sum(month_sample(2026,month,s)) for s in range(5000)) / 5000
            self.assertAlmostEqual(mean, RAIN_DAYS[month - 1], delta=0.20)

if __name__ == "__main__":
    unittest.main(verbosity=2)
