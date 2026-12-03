#!/bin/sh
# Ratchet: cap the image views that decode at full size (ALE-25).

cd "$(dirname "$0")/../.." || exit 1

max=${KFIMAGE_MAX:-9}
raw=$(
    find Aletheia -name '*.swift' ! -path 'Aletheia/Components/CoverImage.swift' | while read -r file; do
        awk -v file="$file" '
            function site(x) { return index(line[x], "KFImage(") || index(line[x], "KFAnimatedImage(") }
            { line[NR] = $0 }
            END {
                for (n = 1; n <= NR; n++) {
                    if (!site(n)) continue
                    processed = 0
                    for (m = n; m <= n + 10 && m <= NR; m++) {
                        if (m > n && site(m)) break
                        if (index(line[m], "setProcessor(") || index(line[m], ".processor(")) processed = 1
                    }
                    if (!processed) print file ":" n
                }
            }' "$file"
    done
    grep -rn 'decode: \.original' Aletheia --include='*.swift' | grep -v '^Aletheia/Components/CoverImage.swift:' | cut -d: -f1,2
)
count=$(printf '%s\n' "$raw" | grep -c .)

if [ "$count" -gt "$max" ]; then
    echo "raw KFImage: $count plain KFImage( sites with no processor, the limit is $max."
    echo "A plain KFImage decodes the full image; a saved panel crop was 12-50 MB each (ALE-25)."
    echo "Use CoverImage with a decode: size, or add .setProcessor(CoverDownsampler(...)) or a"
    echo "DownsamplingImageProcessor. If a full-size decode is truly needed (a zoom viewer), raise"
    echo "max in .github/scripts/raw-kfimage.sh in the same change, with the reason."
    echo "Allowed full-size sites:"
    echo "  PanelBookmarkDetailScreen.swift: the panel preview and zoom viewer (shown at full width and zoomable)."
    echo "  DetailsCovers.swift: the zoom viewer (zoomable) and the Artwork hero (.original, the full artwork)."
    echo "  DetailsTrackerLink.swift and DetailsTracking.swift: tracker thumbnails (small tracker images)."
    echo "  SourceIcon.swift: small source icons."
    echo "  CommentMedia.swift and ReaderCommentsSheet.swift: animated comment media and avatars (Kingfisher's downsampling drops animation)."
    printf '%s\n' "$raw"
    exit 1
fi
