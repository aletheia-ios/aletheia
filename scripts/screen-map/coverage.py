#!/usr/bin/env python3
import json
import os
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

repo = Path(__file__).resolve().parents[2]
common = subprocess.run(
    ["git", "-C", str(repo), "rev-parse", "--path-format=absolute", "--git-common-dir"],
    capture_output=True, text=True, check=True,
).stdout.strip()
nodes_path = Path(os.environ.get("SCREEN_MAP_NODES") or Path(common).parent / ".local/screen-map/screens.json")
shots = Path(sys.argv[1]) if len(sys.argv) > 1 else repo / ".local/screen-map/shots"

nodes = json.loads(nodes_path.read_text())["nodes"]
captured = {p.stem for p in shots.glob("*.png")}
ids = {n["id"] for n in nodes}

missing = defaultdict(lambda: defaultdict(list))
for n in nodes:
    if n["id"] not in captured:
        missing[n["area"]][n["kind"]].append(n["id"])

print(f"{len(ids & captured)}/{len(ids)} captured")
for area in sorted(missing):
    count = sum(len(v) for v in missing[area].values())
    print(f"\n{area}: {count} missing")
    for kind in sorted(missing[area]):
        print(f"  {kind} ({len(missing[area][kind])})")
        for node_id in sorted(missing[area][kind]):
            print(f"    {node_id}")

orphans = sorted(captured - ids)
if orphans:
    print("\nPNGs with no node:")
    for stem in orphans:
        print(f"  {stem}.png")
