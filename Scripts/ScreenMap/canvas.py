#!/usr/bin/env python3
import hashlib
import json
import sys
from collections import defaultdict, deque
from pathlib import Path

WIDTH = 660
SHOT_HEIGHT = 1700
BARE_HEIGHT = 380
GAP = 40
PAD = 60
LABEL = 80
COLUMN_LIMIT = 4
ROW_LIMIT = 16000


def node_id(screen_id: str) -> str:
    return hashlib.sha1(screen_id.encode()).hexdigest()[:16]


def edge_id(edge: dict) -> str:
    return hashlib.sha1("|".join((edge["from"], edge["to"], edge["trigger"])).encode()).hexdigest()[:16]


def ranks(nodes: list, edges: list) -> list:
    ids = [n["id"] for n in nodes]
    inside = set(ids)
    out = defaultdict(list)
    incoming = set()

    for e in edges:
        if e["from"] in inside and e["to"] in inside and e["from"] != e["to"]:
            out[e["from"]].append(e["to"])
            incoming.add(e["to"])

    entries = [i for i in ids if i not in incoming] or ids[:1]
    depth = {i: 0 for i in entries}
    queue = deque(entries)

    while queue:
        current = queue.popleft()

        for nxt in out[current]:
            if nxt not in depth:
                depth[nxt] = depth[current] + 1
                queue.append(nxt)

    last = max(depth.values(), default=-1) + 1

    for i in ids:
        depth.setdefault(i, last)

    grouped = defaultdict(list)

    for i in ids:
        grouped[depth[i]].append(i)

    return [grouped[d] for d in sorted(grouped)]


def text(screen: dict, captured: bool) -> str:
    lines = [
        f"## {screen['title']}",
        f"`{screen['id']}`",
        f"{screen['kind']} · {screen['state']}",
        f"view: {screen['view']}",
        f"file: {screen['file']}",
        f"setup: {screen['setup']}",
        "",
        f"![[shots/{screen['id']}.png]]" if captured else "not captured",
    ]

    return "\n".join(lines)


def layout_area(area: str, nodes: list, edges: list, captured: set) -> tuple:
    by_id = {n["id"]: n for n in nodes}
    placed = []
    x = PAD
    height = 0

    for rank in ranks(nodes, edges):
        rank.sort(key=lambda i: (i not in captured, i))
        columns = [rank[c:c + COLUMN_LIMIT] for c in range(0, len(rank), COLUMN_LIMIT)]

        for column in columns:
            y = LABEL + PAD

            for i in column:
                h = SHOT_HEIGHT if i in captured else BARE_HEIGHT
                placed.append({
                    "id": node_id(i), "type": "text", "text": text(by_id[i], i in captured),
                    "x": x, "y": y, "width": WIDTH, "height": h,
                })
                y += h + GAP

            height = max(height, y - GAP)
            x += WIDTH + GAP

    return placed, x - GAP + PAD, height + PAD


def build(data: dict, captured: set) -> dict:
    by_area = defaultdict(list)

    for n in data["nodes"]:
        by_area[n["area"]].append(n)

    canvas_nodes = []
    ox = oy = row_height = 0

    for area in sorted(by_area):
        placed, width, height = layout_area(area, by_area[area], data["edges"], captured)

        if ox and ox + width > ROW_LIMIT:
            ox = 0
            oy += row_height + 2 * PAD
            row_height = 0

        for p in placed:
            p["x"] += ox
            p["y"] += oy

        canvas_nodes.append({
            "id": node_id(f"group:{area}"), "type": "group", "label": area,
            "x": ox, "y": oy, "width": width, "height": height + LABEL,
        })
        canvas_nodes.extend(placed)
        ox += width + 2 * PAD
        row_height = max(row_height, height + LABEL)

    canvas_edges = []

    for e in data["edges"]:
        label = e["trigger"] if e["gesture"] in ("", "auto", None) else f"{e['trigger']} ({e['gesture']})"
        canvas_edges.append({
            "id": edge_id(e), "fromNode": node_id(e["from"]), "toNode": node_id(e["to"]), "label": label,
        })

    return {"nodes": canvas_nodes, "edges": canvas_edges}


def check(data: dict, canvas: dict, shots: Path) -> None:
    screens = {node_id(n["id"]) for n in data["nodes"]}
    texts = [n for n in canvas["nodes"] if n["type"] == "text"]
    groups = [n for n in canvas["nodes"] if n["type"] == "group"]

    assert sorted(n["id"] for n in texts) == sorted(screens), "screen nodes do not match screens.json"
    assert len({n["id"] for n in canvas["nodes"]}) == len(canvas["nodes"]), "duplicate node id"
    assert len(canvas["edges"]) == len(data["edges"]), "edge count differs"
    assert len({e["id"] for e in canvas["edges"]}) == len(canvas["edges"]), "duplicate edge id"
    assert all(e["fromNode"] in screens and e["toNode"] in screens for e in canvas["edges"]), "dangling edge"

    boxes = texts + groups

    for i, a in enumerate(texts):
        for b in boxes[i + 1:]:
            if b["type"] == "group":
                continue

            apart = (a["x"] + a["width"] <= b["x"] or b["x"] + b["width"] <= a["x"]
                     or a["y"] + a["height"] <= b["y"] or b["y"] + b["height"] <= a["y"])
            assert apart, f"nodes overlap: {a['id']} {b['id']}"

    for i, a in enumerate(groups):
        for b in groups[i + 1:]:
            apart = (a["x"] + a["width"] <= b["x"] or b["x"] + b["width"] <= a["x"]
                     or a["y"] + a["height"] <= b["y"] or b["y"] + b["height"] <= a["y"])
            assert apart, f"groups overlap: {a['label']} {b['label']}"

    for n in texts:
        assert any(
            g["x"] <= n["x"] and g["y"] <= n["y"]
            and n["x"] + n["width"] <= g["x"] + g["width"] and n["y"] + n["height"] <= g["y"] + g["height"]
            for g in groups
        ), f"node outside every group: {n['id']}"

        if "![[" in n["text"]:
            name = n["text"].split("![[shots/")[1].split("]]")[0]
            assert (shots / name).is_file(), f"missing png {name}"


def main() -> None:
    nodes_path, shots, out = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
    data = json.loads(nodes_path.read_text())
    captured = {p.stem for p in shots.glob("*.png")}
    canvas = build(data, captured)
    check(data, canvas, shots)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(canvas, indent=1, ensure_ascii=False))
    groups = sum(1 for n in canvas["nodes"] if n["type"] == "group")
    print(f"{len(canvas['nodes']) - groups} screens, {len(canvas['edges'])} edges, {groups} groups, "
          f"{out.stat().st_size} bytes")


if __name__ == "__main__":
    main()
