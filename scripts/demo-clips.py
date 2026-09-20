#!/usr/bin/env python3

import re
import sys
from pathlib import Path

MARKER = re.compile(r"DEMO-CLIP (\S+) (start|end) ([0-9.]+)")

PAD = 0.4


def main(log: Path, rolling: float) -> None:
    edges: dict[str, dict[str, float]] = {}
    order: list[str] = []

    for line in log.read_text(errors="replace").splitlines():
        found = MARKER.search(line)
        if not found:
            continue
        slug, edge, stamp = found.group(1), found.group(2), float(found.group(3))
        if slug not in edges:
            edges[slug] = {}
            order.append(slug)
        edges[slug].setdefault(edge, stamp)

    for slug in order:
        pair = edges[slug]
        if "start" not in pair or "end" not in pair:
            continue
        start = max(pair["start"] - rolling - PAD, 0)
        length = pair["end"] - pair["start"] + PAD
        print(f"{slug} {start:.2f} {length:.2f}")


if __name__ == "__main__":
    main(Path(sys.argv[1]), float(sys.argv[2]))
