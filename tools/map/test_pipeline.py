"""Tests for the offline map pipeline: the NH 48 pilot compiler and what it produced.

Run from the project folder:
    python -I -m unittest discover -s tools/map -t tools/map

The compile tests need the two raw downloads (OSM query and SRTM tile) in map_data/raw, next to the project, or in the
folder named by INDIA_BY_TRUCK_RAW. Without them those tests are skipped, not passed. Each compile takes about 15 s.
"""
import hashlib
import json
import math
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]
RAW = Path(os.environ.get("INDIA_BY_TRUCK_RAW", str(PROJECT.parents[1] / "map_data" / "raw")))
CONFIG = HERE / "corridors" / "nh48_sira.json"
COMMITTED = PROJECT / "map" / "nh48_sira"
COMPILER = HERE / "compile_corridor.py"
RAW_FILES = ["sira_overpass.json", "N13E076.hgt.gz", "provenance.json"]


def have_raw():
    return all((RAW / n).is_file() for n in RAW_FILES)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def compile_to(out_dir, raw=RAW):
    return subprocess.run(
        [sys.executable, "-I", str(COMPILER), "--config", str(CONFIG), "--raw", str(raw), "--out", str(out_dir)],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300)


class Committed(unittest.TestCase):
    """The map that ships with the game."""

    @classmethod
    def setUpClass(cls):
        with open(COMMITTED / "map.json", encoding="utf-8") as f:
            cls.m = json.load(f)
        with open(COMMITTED / "manifest.json", encoding="utf-8") as f:
            cls.man = json.load(f)
        with open(COMMITTED / "verification.json", encoding="utf-8") as f:
            cls.ver = json.load(f)

    def test_manifest_digest_matches_the_map_file(self):
        self.assertEqual(self.man["files"]["map.json"]["sha256"], sha256(COMMITTED / "map.json"))
        self.assertEqual(self.man["files"]["map.json"]["bytes"], (COMMITTED / "map.json").stat().st_size)

    def test_every_measured_check_passes_and_review_items_are_listed(self):
        checks = self.ver["checks"] if isinstance(self.ver, dict) else self.ver
        statuses = [c["status"] for c in checks]
        self.assertNotIn("fail", statuses)
        self.assertGreaterEqual(statuses.count("pass"), 20)
        self.assertGreaterEqual(statuses.count("review"), 1, "things nobody has verified must be listed as such")
        self.assertEqual(self.man["review"]["status"], "unreviewed")

    def test_source_digests_and_licences_are_recorded(self):
        for key in ("osm", "dem"):
            src = self.man["sources"][key]
            self.assertEqual(len(src["sha256"]), 64)
            self.assertTrue(src["fetched_utc"].endswith("Z"))
            self.assertTrue(src["licence"])
        self.assertIn("OpenStreetMap contributors", self.man["attribution"])
        self.assertIn("Open Database Licence", self.man["licences"]["osm"])

    def test_schema(self):
        m = self.m
        self.assertEqual(m["schema"], 1)
        t = m["terrain"]
        self.assertEqual(len(t["h_cm"]), t["nx"] * t["nz"])
        self.assertEqual(t["step"], 10.0)
        self.assertEqual(m["cell_m"], 250.0)
        ids = [e["id"] for e in m["edges"]]
        self.assertEqual(len(ids), len(set(ids)), "edge ids are unique")
        for e in m["edges"]:
            self.assertEqual(len(e["pts"]) % 3, 0)
            self.assertGreaterEqual(len(e["pts"]), 6)
            self.assertIn(e["from"], m["nodes"])
            self.assertIn(e["to"], m["nodes"])
            for v in e["pts"]:
                self.assertTrue(math.isfinite(v))
            for key in ("kind", "lanes", "oneway", "speed_kmh", "wl", "wr", "pl", "pr", "mark", "drive_off", "bridges"):
                self.assertIn(key, e)
        for tr in m["trees"]:
            self.assertEqual(len(tr), 5)
        self.assertEqual(len(m["median"]["pts"]) // 3, len(m["median"]["gap"]))
        self.assertEqual(len(m["median"]["gap"]), len(m["median"]["bridge"]))

    def test_heights_agree_where_edges_meet(self):
        ends = {}
        for e in self.m["edges"]:
            p = e["pts"]
            ends.setdefault(e["from"], []).append(p[1])
            ends.setdefault(e["to"], []).append(p[-2])
        worst = max(max(v) - min(v) for v in ends.values())
        self.assertLessEqual(worst, 0.5)

    def test_carriageways_are_one_way_and_left_of_each_other(self):
        edges = {e["id"]: e for e in self.m["edges"]}
        for e in edges.values():
            if e["kind"] == "carriageway":
                self.assertTrue(e["oneway"])
                self.assertEqual(e["drive_off"], 3.5)
        # The two carriageways overlap in z only partly, so compare against every southbound point, not one edge's.
        sb = [(p[i + 2], p[i]) for p in (edges["sb_00"]["pts"], edges["sb_01"]["pts"]) for i in range(0, len(p), 3)]
        for name in ("nb_00", "nb_01", "nb_02", "nb_03"):
            nb = edges[name]["pts"]
            mid = (len(nb) // 3 // 2) * 3
            nb_x, nb_z = nb[mid], nb[mid + 2]
            near_x = min(sb, key=lambda s: abs(s[0] - nb_z))
            self.assertLess(abs(near_x[0] - nb_z), 10.0, name + ": a southbound point lies across from the middle of it")
            self.assertLess(nb_x, near_x[1], name + ": northbound is on the west side, so traffic keeps left")

    def test_no_real_business_names_in_the_output(self):
        text = (COMMITTED / "map.json").read_text(encoding="utf-8")
        for word in ("Bharat Petroleum", "Indian Oil", "Hindustan", "Reliance", "Shell", "Highway King"):
            self.assertNotIn(word, text)
        for b in self.m["buildings"]:
            self.assertNotIn("name", b)
        self.assertTrue(self.m["facility"]["fictional"])

    def test_gradients_and_clearances_follow_the_rules(self):
        rules = self.m["rules"]
        for e in self.m["edges"]:
            if e["kind"] != "carriageway":
                continue
            # Over 30 m windows, as the rule is meant: heights are stored to the centimetre, so a single 5 m segment can
            # read 0.2 % off.
            p = e["pts"]
            n = len(p) // 3
            cum = [0.0]
            for i in range(1, n):
                cum.append(cum[-1] + math.hypot(p[3 * i] - p[3 * i - 3], p[3 * i + 2] - p[3 * i - 1]))
            j = 0
            for i in range(n):
                j = max(j, i)
                while j < n - 1 and cum[j] - cum[i] < 30.0:
                    j += 1
                run = cum[j] - cum[i]
                if run < 27.0:
                    break
                self.assertLessEqual(abs(p[3 * j + 1] - p[3 * i + 1]) / run, rules["max_grade_main"] + 0.002, e["id"])
        self.assertEqual(rules["clearance_m"], 5.5)


@unittest.skipUnless(have_raw(), "raw downloads not found (map_data/raw)")
class Compile(unittest.TestCase):
    """Recompiling from the recorded raw files."""

    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="ibt_map_"))
        cls.a = cls.tmp / "a"
        cls.b = cls.tmp / "b"
        cls.ra = compile_to(cls.a)
        cls.rb = compile_to(cls.b)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def test_both_compiles_succeed(self):
        self.assertEqual(self.ra.returncode, 0, self.ra.stdout + self.ra.stderr)
        self.assertEqual(self.rb.returncode, 0, self.rb.stdout + self.rb.stderr)

    def test_output_is_deterministic(self):
        self.assertEqual((self.a / "map.json").read_bytes(), (self.b / "map.json").read_bytes())
        ma = json.loads((self.a / "manifest.json").read_text(encoding="utf-8"))
        mb = json.loads((self.b / "manifest.json").read_text(encoding="utf-8"))
        ma["compiler"].pop("generated_utc")
        mb["compiler"].pop("generated_utc")
        self.assertEqual(ma, mb)

    def test_shipped_map_is_what_the_compiler_makes_today(self):
        self.assertEqual(sha256(COMMITTED / "map.json"), sha256(self.a / "map.json"),
                         "map/nh48_sira/map.json is out of date: recompile it")

    def test_recorded_digests_match_the_raw_files(self):
        prov = json.loads((RAW / "provenance.json").read_text(encoding="utf-8"))
        text = json.dumps(prov)
        for name in ("sira_overpass.json", "N13E076.hgt.gz"):
            self.assertIn(sha256(RAW / name), text, "provenance.json records the digest of " + name)

    def test_a_changed_input_is_refused(self):
        bad = self.tmp / "raw_bad"
        bad.mkdir()
        for n in RAW_FILES:
            shutil.copy(RAW / n, bad / n)
        with open(bad / "sira_overpass.json", "ab") as f:
            f.write(b" ")
        r = compile_to(self.tmp / "c", raw=bad)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("does not match provenance.json", (r.stdout + r.stderr).lower())
        self.assertFalse((self.tmp / "c" / "map.json").exists(), "nothing is written from changed input")


if __name__ == "__main__":
    unittest.main()
