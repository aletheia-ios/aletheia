#!/bin/sh
# Ratchet: a screen this branch adds to Demos/ScreenMap/screens.json must be named in the demo
# tests by a string literal, as capture("<id>", ...) or openSheet(..., as: "<id>") does.
# A node nothing shoots is a screen the map lists and no run ever produces: ALE-27 added
# reader.comments.collapsed, fetched-replies and twin-sources to the map before the captures
# that shoot them, and a fix round had to add them. Nodes already unshot on the base are
# allowed, so this fails only on what HEAD adds.
#
# Usage: .github/scripts/screen-map-captures.sh [base]   (default: origin/main)

cd "$(dirname "$0")/../.." || exit 1
base=${1:-origin/main}
nodes=Demos/ScreenMap/screens.json
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT

ids() {
	python3 -c 'import json,sys
for node in json.load(open(sys.argv[1]))["nodes"]: print(node["id"])' "$1" | sort -u
}

# Swift only: screens.json itself names every id, so scanning it would match every node.
named=$(grep -rhoE --include='*.swift' '"[^"]+"' Demos | sed -E 's/^"//; s/"$//' | sort -u)

# A shallow CI checkout has no base ref, and an empty base would flag every unshot node.
if ! git rev-parse --verify --quiet "$base^{commit}" > /dev/null; then
	git fetch --quiet --no-tags --depth=1 origin "+refs/heads/${base#origin/}:refs/remotes/$base" || {
		echo "screen-map-captures: cannot find or fetch $base" >&2
		exit 2
	}
fi

ids "$nodes" > "$tmp/head.txt"
if git show "$base:$nodes" > "$tmp/base.json" 2>/dev/null; then
	ids "$tmp/base.json" > "$tmp/base.txt"
else
	: > "$tmp/base.txt"
fi

bad=$(comm -23 "$tmp/head.txt" "$tmp/base.txt" | grep -vxF "$named")
if [ -n "$bad" ]; then
	echo "screen-map-captures: $nodes adds screens that no demo test names:"
	echo "$bad"
	echo
	echo "Each new node needs a capture(\"<id>\", settledOn: ...) in a Demos/ScreenMap test that"
	echo "reaches the screen (or an openSheet(..., as: \"<id>\")), in the same change (see Demos/ScreenMap/Reader/ScreenMapReaderLeftovers.swift)."
	echo "The map and the tests must land together, or the map lists a screen no run produces."
	exit 1
fi
