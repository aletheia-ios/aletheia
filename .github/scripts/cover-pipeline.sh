#!/bin/sh
# Ratchet: image views go through CoverImage, not a hand-built KFImage chain (ALE-25).

cd "$(dirname "$0")/../.." || exit 1

max=13
sites=$(
    grep -rn -e 'KFImage(' -e 'KFAnimatedImage(' Aletheia --include='*.swift' |
        grep -v '^Aletheia/Components/CoverImage.swift:' |
        cut -d: -f1,2
)
count=$(printf '%s\n' "$sites" | grep -c .)

if [ "$count" -gt "$max" ]; then
    echo "cover pipeline: $count KFImage( sites outside CoverImage.swift, the limit is $max."
    echo "A hand-built KFImage chain copies CoverImage's decode size, placeholder and fade, and"
    echo "the copies drift: ALE-25's Saved Panels grid and recommendation feed re-faded on load"
    echo "until each moved back to CoverImage. Use CoverImage(url:, decode: .fill(size)), with"
    echo "placeholderOpacity if the fade differs. If a site truly needs its own chain (a zoom"
    echo "viewer, an animated image, a small icon), raise max here in the same change and say why."
    printf '%s\n' "$sites"
    exit 1
fi
