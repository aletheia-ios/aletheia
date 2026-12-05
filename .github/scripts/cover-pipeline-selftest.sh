#!/bin/sh
# Test: cover-pipeline.sh fails a new hand-built KFImage chain and an extra one in an allowed file (ALE-26).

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

first="$tmp/new-file"
copy_tree "$first" || exit 1
printf 'let planted = KFImage(url)\n' >"$first/Aletheia/Components/Planted.swift"
if (cd "$first" && sh .github/scripts/cover-pipeline.sh >/dev/null 2>&1); then
    echo "cover-pipeline.sh passed a new file with a hand-built KFImage chain."
    exit 1
fi

second="$tmp/third-site"
copy_tree "$second" || exit 1
printf 'let extra = KFImage(url)\n' >>"$second/Aletheia/Screens/Details/Components/Metadata/DetailsCovers.swift"
if (cd "$second" && sh .github/scripts/cover-pipeline.sh >/dev/null 2>&1); then
    echo "cover-pipeline.sh passed a third KFImage site in DetailsCovers.swift."
    exit 1
fi
