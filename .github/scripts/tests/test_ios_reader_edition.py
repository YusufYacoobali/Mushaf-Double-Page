"""Exercise the simulator's actual plist and page-cache entry points."""
import json
import os
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
import unittest

SCRIPTS = Path(__file__).resolve().parents[1]


class SimulatorEditionTests(unittest.TestCase):
    def test_edition_selection_and_cache_isolation(self):
        with tempfile.TemporaryDirectory() as directory:
            data = Path(directory)
            prefs = data / "Library/Preferences/reader.plist"
            cache = data / "cache"
            env = dict(os.environ, READER_QA_SINGLE_ZOOM="100", READER_QA_SPREAD_ZOOM="100")
            seed = ["bash", SCRIPTS / "seed_simulator_reading_page.sh", "test", "reader", data]
            assets = [sys.executable, SCRIPTS / "reader_asset_cache.py", "--data", data,
                      "--prefs", prefs, "--cache", cache]
            for edition, page in [("indopak_tajweed", 4), ("madani_shamarly_15", 8)]:
                env.update(READER_QA_EDITION=edition, READER_QA_PAGE=str(page))
                subprocess.run(seed, env=env, capture_output=True, check=True)
                values = plistlib.loads(prefs.read_bytes())
                self.assertEqual(values["flutter.mushaf"], edition)
                self.assertEqual(values[f"flutter.CurrentPage1_{edition}"], page)
                self.assertEqual(values["flutter.quran_single_page_scale"], 1)
                self.assertEqual(values["flutter.quran_landscape_page_scale"], 1)
            self.assertEqual(values["flutter.CurrentPage1_indopak_tajweed"], 4)
            marker = "flutter.madani_shamarly_15_version3"
            prefs.write_bytes(plistlib.dumps(dict(values, **{marker: 7})))
            pages = data / "Documents/madani_shamarly_15"
            pages.mkdir(parents=True)
            for i in range(1, 561):
                (pages / f"{i}.webp").write_bytes(str(i).encode())
            for command in ["wait", "export"]:
                subprocess.run(assets + [command], check=True, env=env, timeout=10, capture_output=True)
            self.assertEqual(len(json.loads((cache / "pages.json").read_text())["files"]), 560)
            prefs.write_bytes(plistlib.dumps(values))
            (pages / "560.webp").unlink()
            subprocess.run(assets + ["import"], check=True, env=env, capture_output=True)
            self.assertEqual(plistlib.loads(prefs.read_bytes())[marker], 7)
            self.assertEqual((pages / "560.webp").read_bytes(), b"560")
            env["READER_QA_EDITION"] = "indopak_tajweed"
            result = subprocess.run(assets + ["import"], env=env, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn(b"wrong cached Mushaf", result.stderr)
