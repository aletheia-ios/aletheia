#!/usr/bin/env python3
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).parent))

import canvas


def screen(i, area="a"):
    return {"id": i, "title": i, "area": area, "kind": "screen", "state": "populated",
            "view": "V", "file": "f:1", "setup": "s", "notes": "", "group": 0}


def edge(a, b):
    return {"from": a, "to": b, "trigger": "tap", "gesture": "tap", "file": "f:1"}


class CanvasTests(unittest.TestCase):
    def test_build_passes_check_and_orders_by_rank(self):
        data = {
            "nodes": [screen("a.x"), screen("a.y"), screen("a.z"), screen("b.p", "b")],
            "edges": [edge("a.x", "a.y"), edge("a.y", "a.z"), edge("a.z", "b.p")],
        }

        with tempfile.TemporaryDirectory() as tmp:
            shots = Path(tmp)
            (shots / "a.x.png").write_bytes(b"")
            built = canvas.build(data, {"a.x"})
            canvas.check(data, built, shots)

        xs = {n["id"]: n["x"] for n in built["nodes"] if n["type"] == "text"}
        self.assertLess(xs[canvas.node_id("a.x")], xs[canvas.node_id("a.y")])
        self.assertLess(xs[canvas.node_id("a.y")], xs[canvas.node_id("a.z")])
        self.assertEqual(built, canvas.build(data, {"a.x"}))

    def test_check_rejects_missing_png(self):
        data = {"nodes": [screen("a.x")], "edges": []}

        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(AssertionError):
                canvas.check(data, canvas.build(data, {"a.x"}), Path(tmp))


if __name__ == "__main__":
    unittest.main()
