#!/bin/sh
# Ratchet: image views go through CoverImage, not a hand-built KFImage chain (ALE-25, ALE-26).

cd "$(dirname "$0")/../.." || exit 1

# Each file allowed its own chain, exactly how many KFImage or KFAnimatedImage calls it holds, and why.
allowed='Aletheia/Components/CommentMedia.swift 1 animated comment media: Kingfisher downsampling drops animation
Aletheia/Screens/Reader/Components/ReaderCommentsSheet.swift 1 animated comment avatars: Kingfisher downsampling drops animation
Aletheia/Components/SourceIcon.swift 1 small source icons: local files fit in a fixed square, no placeholder
Aletheia/Screens/Settings/Components/TrackingCard.swift 1 tracker account avatar: a person glyph while loading or on failure, not a cover
Aletheia/Screens/Details/Components/Shell/DetailsBackdrop.swift 1 Details backdrop: one chain draws the sharp layer and a blurred layer through a composed blur processor
Aletheia/Screens/Details/Components/Metadata/DetailsCovers.swift 2 covers backdrop (decoded at 1x behind a blur, no placeholder or failure glyph) and zoom viewer (zoomable, full size)
Aletheia/Screens/Bookmarks/PanelBookmarkDetailScreen.swift 1 panel zoom viewer: zoomable, full size'

sites=$(
    grep -rnoF -e 'KFImage(' -e 'KFAnimatedImage(' -e 'KFImage.url(' -e 'KFAnimatedImage.url(' Aletheia --include='*.swift' |
        grep -v '^Aletheia/Components/CoverImage.swift:' |
        cut -d: -f1,2
)
over=$(
    printf '%s\n' "$sites" | grep . | cut -d: -f1 | sort | uniq -c | while read -r count file; do
        limit=$(printf '%s\n' "$allowed" | awk -v file="$file" '$1 == file { print $2 }')
        [ "$count" -gt "${limit:-0}" ] && printf '%s\n' "$sites" | grep "^$file:"
    done
)
under=$(
    printf '%s\n' "$allowed" | while read -r file limit reason; do
        count=$(printf '%s\n' "$sites" | grep -c "^$file:")
        [ "$count" -lt "$limit" ] && printf '%s: %s sites, allowed %s. Lower its count in allowed, or remove its line if none are left.\n' "$file" "$count" "$limit"
    done
)

if [ -n "$over" ] || [ -n "$under" ]; then
    if [ -n "$over" ]; then
        echo "cover pipeline: KFImage( sites outside CoverImage.swift beyond the allowed list:"
        printf '%s\n' "$over"
    fi
    if [ -n "$under" ]; then
        echo "cover pipeline: allowed counts above the sites in the tree:"
        printf '%s\n' "$under"
    fi
    echo "A hand-built KFImage chain copies CoverImage's decode size, placeholder and fade, and"
    echo "the copies drift: ALE-25's Saved Panels grid and recommendation feed re-faded on load"
    echo "until each moved back to CoverImage. Use CoverImage(url:, decode: .fill(size)), with"
    echo "placeholderOpacity if the fill differs and onLoad if the layout needs the image size."
    echo "If a site truly needs its own chain, add it to allowed here in the same change, with why."
    echo "Allowed sites:"
    printf '%s\n' "$allowed" | sed 's/^/  /'
    exit 1
fi
