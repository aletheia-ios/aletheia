#!/bin/sh
# Test: raw-kfimage.sh catches the full-size sites it exists for, from any directory (ALE-25).

cd "$(dirname "$0")/../.." || exit 1

tmp=$(mktemp -d "${TMPDIR:-/tmp}/raw-kfimage.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/Aletheia/Components" "$tmp/.github/scripts"
printf 'let animated = KFAnimatedImage(url)\n' >"$tmp/Aletheia/Components/Animated.swift"
printf 'let original = CoverImage(url, decode: .original)\n' >"$tmp/Aletheia/Components/Original.swift"
cp .github/scripts/raw-kfimage.sh "$tmp/.github/scripts/raw-kfimage.sh"

# A plain KFImage( site too, so a run from the wrong directory finds none and still passes.
printf 'let plain = KFImage(url)\n' >"$tmp/Aletheia/Components/Plain.swift"

if (
    cd "$tmp/Aletheia" &&
        KFIMAGE_MAX=0 sh ../.github/scripts/raw-kfimage.sh >/dev/null 2>&1
); then
    echo "raw-kfimage.sh passed a tree of full-size image sites, so it misses some it exists for."
    echo "It must count KFAnimatedImage(, decode: .original and plain KFImage(, and it must find"
    echo "the tree when run from a subdirectory: ALE-25 found all three gaps after review."
    exit 1
fi

# A KFImage.url( builder with no processor decodes full size too; it must not slip past the ratchet.
builder="$tmp/builder"
mkdir -p "$builder/Aletheia/Components" "$builder/.github/scripts"
printf 'let builder = KFImage.url(url)\n' >"$builder/Aletheia/Components/Builder.swift"
cp .github/scripts/raw-kfimage.sh "$builder/.github/scripts/raw-kfimage.sh"
if (cd "$builder" && KFIMAGE_MAX=0 sh .github/scripts/raw-kfimage.sh >/dev/null 2>&1); then
    echo "raw-kfimage.sh passed a plain KFImage.url( builder, so it misses the builder form."
    echo "KFImage.url( and KFAnimatedImage.url( decode full size like KFImage( (ALE-26 found this gap)."
    exit 1
fi
