#!/bin/sh
# Swift source writes an ellipsis as three ASCII dots, as `make` output does. A typographic
# ellipsis (U+2026) in a label, caption or truncation looks different from the rest of the app
# and from what a sibling helper produces, so the two copies drift. ALE-27's origin marker
# truncation shipped "…" beside a "..." sibling until review caught it. Write "..." in the
# source (see Aletheia/Utilities/OriginMarker.swift). Run from the repo root.
cd "$(dirname "$0")/../.." || exit 1

bad=$(grep -rnF '…' Aletheia Tests Demos --include='*.swift')
if [ -n "$bad" ]; then
    echo "ascii-ellipsis: a typographic ellipsis (U+2026) in Swift source; write three ASCII dots (\"...\") to match the rest of the app's text:"
    echo "$bad"
    exit 1
fi
