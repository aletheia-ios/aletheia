#!/usr/bin/env python3
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).parent))

import stamp


class StampTests(unittest.TestCase):
    def test_stamps_fresh_png_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            nodes = tmp / "screens.json"
            nodes.write_text(json.dumps({"nodes": [
                {"id": "a.fresh"},
                {"id": "a.old", "shotVersion": "1.7.0"},
                {"id": "a.none"},
            ]}))
            (tmp / "a.old.png").write_bytes(b"")
            (tmp / "a.fresh.png").write_bytes(b"")
            os.utime(tmp / "a.old.png", (1000, 1000))
            os.utime(tmp / "a.fresh.png", (3000, 3000))

            stamp.stamp(nodes, tmp, "1.9.0", "abc1234", since=2000)
            data = json.loads(nodes.read_text())

        by_id = {n["id"]: n for n in data["nodes"]}
        self.assertEqual(data["app"], {"version": "1.9.0", "commit": "abc1234"})
        self.assertEqual(by_id["a.fresh"]["shotVersion"], "1.9.0")
        self.assertEqual(by_id["a.old"]["shotVersion"], "1.7.0")
        self.assertNotIn("shotVersion", by_id["a.none"])

    def test_commit_override(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            nodes = tmp / "screens.json"
            nodes.write_text(json.dumps({"nodes": []}))

            subprocess.run(
                [sys.executable, "-I", str(Path(__file__).parent / "stamp.py"), str(tmp),
                 "--version", "9.9.9", "--commit", "deadbee"],
                env={**os.environ, "SCREEN_MAP_NODES": str(nodes)}, check=True)

            self.assertEqual(json.loads(nodes.read_text())["app"], {"version": "9.9.9", "commit": "deadbee"})

    def test_release_commit_falls_back_to_head(self):
        self.assertTrue(stamp.release_commit("0.0.0-none"))


if __name__ == "__main__":
    unittest.main()
