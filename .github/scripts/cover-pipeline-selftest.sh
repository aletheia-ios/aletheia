#!/bin/sh
# Test: cover-pipeline.sh passes the tree and fails new, extra, removed and same-line KFImage calls (ALE-26).

cd "$(dirname "$0")/../.." || exit 1

tmp=$(mktemp -d "${TMPDIR:-/tmp}/cover-pipeline.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT

# A fresh copy of the real tree's Aletheia sources and the check, for each case.
copy_tree() {
    dir="$1"
    mkdir -p "$dir/.github/scripts" &&
        cp -R Aletheia "$dir/Aletheia" &&
        cp .github/scripts/cover-pipeline.sh "$dir/.github/scripts/cover-pipeline.sh"
}

check() {
    (cd "$1" && sh .github/scripts/cover-pipeline.sh) >"$1.out" 2>&1
}

drop_first() {
    awk 'index($0, "KFImage(") && !done { done = 1; next } { print }' "$1" >"$1.new" && mv "$1.new" "$1"
}

clean="$tmp/clean"
copy_tree "$clean" || exit 1
if ! check "$clean"; then
    echo "cover-pipeline.sh failed on an unchanged copy of the tree."
    exit 1
fi

new="$tmp/new-file"
copy_tree "$new" || exit 1
printf 'let planted = KFImage(url)\n' >"$new/Aletheia/Components/Planted.swift"
if check "$new" || ! grep -q 'Planted.swift' "$new.out"; then
    echo "cover-pipeline.sh did not name Planted.swift for a new file with a hand-built KFImage chain."
    exit 1
fi

builder="$tmp/builder"
copy_tree "$builder" || exit 1
printf 'let builder = KFImage.url(url)\n' >"$builder/Aletheia/Components/Builder.swift"
if check "$builder" || ! grep -q 'Builder.swift' "$builder.out"; then
    echo "cover-pipeline.sh did not name Builder.swift for a new KFImage.url( builder."
    exit 1
fi

third="$tmp/third-site"
copy_tree "$third" || exit 1
printf 'let extra = KFImage(url)\n' >>"$third/Aletheia/Screens/Details/Components/Metadata/DetailsCovers.swift"
if check "$third" || ! grep -q 'DetailsCovers.swift' "$third.out"; then
    echo "cover-pipeline.sh did not name DetailsCovers.swift for a third KFImage site."
    exit 1
fi

removed="$tmp/removed-site"
copy_tree "$removed" || exit 1
drop_first "$removed/Aletheia/Screens/Details/Components/Metadata/DetailsCovers.swift"
if check "$removed" || ! grep -q 'DetailsCovers.swift' "$removed.out"; then
    echo "cover-pipeline.sh did not name DetailsCovers.swift after one of its two sites was removed."
    exit 1
fi
# Only an allowance is too high here, so no site is beyond the list: the header for those must not print.
if grep -q 'beyond the allowed list' "$removed.out"; then
    echo "cover-pipeline.sh printed the 'beyond the allowed list' header with no site beyond it (ALE-26)."
    exit 1
fi

same_line="$tmp/same-line"
copy_tree "$same_line" || exit 1
icon="$same_line/Aletheia/Components/SourceIcon.swift"
drop_first "$icon"
printf 'let a = KFImage(url); let b = KFImage(url)\n' >>"$icon"
if check "$same_line" || ! grep -q 'SourceIcon.swift' "$same_line.out"; then
    echo "cover-pipeline.sh did not name SourceIcon.swift for two KFImage calls on one line."
    exit 1
fi
