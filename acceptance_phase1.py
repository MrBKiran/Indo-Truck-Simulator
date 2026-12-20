"""Independent Phase 1 cross-checks. Standard library only; it does not import any game code.

Run:  python -I acceptance_phase1.py

These examples recompute numbers the Godot code also produces (axle loads, money fixtures, trip times,
braking distance bands) from the JSON data files, using exact fractions or a different method, so a
mistake in one implementation does not hide a mistake in the other. They do not test the game itself.
"""
import json
import pathlib
import unittest
from fractions import Fraction
from math import floor

ROOT = pathlib.Path(__file__).resolve().parent
TRUCK = json.loads((ROOT / "data" / "trucks.json").read_text())["trucks"]["rigid_4x2_unbranded"]
ECON = json.loads((ROOT / "data" / "economy.json").read_text())
WHEELBASE_MM = round(TRUCK["dimensions_m"]["wheelbase"] * 1000)


def half_up(x: Fraction) -> int:
    return floor(x + Fraction(1, 2))


def axle(cargo_kg: int, pos_mm: int):
    extra = half_up(Fraction(cargo_kg * pos_mm, WHEELBASE_MM))
    return (TRUCK["axle_empty_kg"]["front"] + cargo_kg - extra, TRUCK["axle_empty_kg"]["rear"] + extra)


class Phase1(unittest.TestCase):
    def test_data_invariants(self):
        t = TRUCK
        self.assertEqual(t["tare_kg"], t["axle_empty_kg"]["front"] + t["axle_empty_kg"]["rear"])
        for end in ("front", "rear"):
            self.assertGreaterEqual(t["axle_cap_kg"][end], t["axle_empty_kg"][end])
        self.assertGreaterEqual(t["gvw_cap_kg"], t["tare_kg"] + ECON["cargo"]["crated_spares"]["kg"])
        curve = t["powertrain"]["torque_curve_nm"]
        self.assertTrue(all(a[0] < b[0] for a, b in zip(curve, curve[1:])), "torque curve rpm must increase")
        self.assertEqual(curve[-1], [t["powertrain"]["governed_rpm"], 0])
        gears = t["powertrain"]["gears"]
        self.assertTrue(all(a > b for a, b in zip(gears, gears[1:])), "gear ratios must fall")
        sh = t["powertrain"]["shift"]
        self.assertLess(sh["down_rpm_max"], sh["up_rpm_min"], "shift bands must not overlap (hunting)")
        self.assertGreater(t["tyres"]["mu_dry"], t["tyres"]["mu_wet"])
        for job in ECON["jobs"].values():
            for key in ("driver_fee_paise", "owner_revenue_paise"):
                self.assertIsInstance(job[key], int)
            self.assertLess(job["driver_fee_paise"], job["owner_revenue_paise"])
        for toll in ECON["tolls"].values():
            self.assertIsInstance(toll["fee_paise"], int)
            self.assertTrue(toll["fictional"])

    def test_axle_loads_exact(self):
        self.assertEqual(axle(8000, 3500), (5800, 9700))
        self.assertEqual(axle(8000, 4500), (4200, 11300))
        cap_rear = TRUCK["axle_cap_kg"]["rear"]
        legal = [p for p in range(0, 5001, 250) if axle(8000, p)[1] <= cap_rear]
        self.assertEqual(max(legal), 4250, "8 t: the rear axle limit is crossed between 4.25 m and 4.50 m")
        # exact crossing point for 8 t: 4,312.5 mm
        self.assertEqual(Fraction((cap_rear - TRUCK["axle_empty_kg"]["rear"]) * WHEELBASE_MM, 8000), Fraction(8625, 2))
        for cargo in range(0, 11001, 500):
            last = -1
            for pos in range(0, 5001, 125):
                front, rear = axle(cargo, pos)
                self.assertEqual(front + rear, TRUCK["tare_kg"] + cargo)
                self.assertGreaterEqual(rear, last)
                last = rear

    def test_money_fixtures(self):
        diesel = ECON["operating_costs"]["diesel_paise_per_l"]
        reserve = ECON["operating_costs"]["service_reserve_paise_per_km"]
        tolls, meal, km = 40000, 12000, 120
        out = 800000 - (km * diesel) // 4 - tolls - km * reserve - meal   # 4 km/L loaded
        empty = -((km * diesel) // 5) - tolls - km * reserve              # 5 km/L empty return
        loaded = 650000 - (km * diesel) // 4 - tolls - km * reserve
        self.assertEqual(out, 442000)
        self.assertEqual(out + empty, 150000)
        self.assertEqual(out + loaded, 746000)
        self.assertEqual(Fraction(out, 100), 4420)

    def test_trip_minutes(self):
        def trip(segments, meal=0):
            moving = sum(Fraction(real_km, 1) / v * 60 for real_km, _, v in segments)
            world = sum(Fraction(real_km * scale, 1) / v * 60 for real_km, scale, v in segments) + meal
            return moving, world

        self.assertEqual(trip([(12, 1, 60), (18, 6, 60)], 20), (30, 140))
        self.assertEqual(trip([(12, 1, 45), (18, 6, 60)]), (Fraction(34), Fraction(124)))

    def test_braking_distance_bands(self):
        pw, brk = TRUCK["powertrain"], TRUCK["brakes"]
        g = 9.81

        def stop(cargo, mu, v0=60 / 3.6, dt=0.0005):
            m = TRUCK["tare_kg"] + cargo + pw["rotating_mass_kg"]
            cap = min(brk["service_force_max_n"], brk["efficiency"] * mu * (TRUCK["tare_kg"] + cargo) * g)
            v, x, t = v0, 0.0, 0.0
            while v > 0:
                force = cap * min(1.0, t / brk["ramp_up_s"])
                v -= force / m * dt
                x += max(v, 0.0) * dt
                t += dt
            return x

        dry_l, dry_e = stop(8000, TRUCK["tyres"]["mu_dry"]), stop(0, TRUCK["tyres"]["mu_dry"])
        wet_l, wet_e = stop(8000, TRUCK["tyres"]["mu_wet"]), stop(0, TRUCK["tyres"]["mu_wet"])
        self.assertGreater(dry_l, dry_e * 1.1, "a loaded truck needs a longer stop")
        self.assertGreater(wet_e, dry_e * 1.3, "an empty truck loses a lot on a wet road")
        self.assertAlmostEqual(wet_l / wet_e, 1.0, delta=0.1, msg="wet: both loads are grip-limited")
        self.assertTrue(18.0 < dry_e < 25.0 and 24.0 < dry_l < 32.0, (dry_e, dry_l))


if __name__ == "__main__":
    unittest.main(verbosity=2)
