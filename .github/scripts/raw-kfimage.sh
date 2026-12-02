#!/bin/sh
# Ratchet: no new plain KFImage( site that decodes the full picture.
#
# A KFImage with no processor decodes the whole image. A saved panel crop was 12-50 MB each
# (ALE-25). A site counts as processed when its line or the 10 after it set a processor
# (setProcessor or a Downsampling processor). Covers should go through CoverImage with a
# decode: size. The six sites left need the full image: PanelBookmarkDetailScreen.swift (panel
# preview and zoom viewer), DetailsCovers.swift (zoom viewer), DetailsTrackerLink.swift,
# DetailsTracking.swift and SourceIcon.swift. If a full-size decode is truly needed somewhere
# new, raise max here in the same change and say why.

max=6
raw=$(find Aletheia -name '*.swift' ! -path 'Aletheia/Components/CoverImage.swift' | while read -r file; do
    awk -v file="$file" '
        { line[NR] = $0 }
        END {
            for (n = 1; n <= NR; n++) {
                if (index(line[n], "KFImage(") == 0) continue
                processed = 0
                for (m = n; m <= n + 10 && m <= NR; m++)
                    if (index(line[m], "setProcessor") || index(line[m], "Downsampl")) processed = 1
                if (!processed) print file ":" n
            }
        }' "$file"
done)
count=$(printf '%s\n' "$raw" | grep -c .)

if [ "$count" -gt "$max" ]; then
    echo "raw KFImage: $count plain KFImage( sites with no processor, the limit is $max."
    echo "A plain KFImage decodes the full image; a saved panel crop was 12-50 MB each (ALE-25)."
    echo "Use CoverImage with a decode: size, or add .setProcessor(CoverDownsampler(...)) or a"
    echo "DownsamplingImageProcessor. If a full-size decode is truly needed (a zoom viewer), raise"
    echo "max in .github/scripts/raw-kfimage.sh in the same change, with the reason."
    printf '%s\n' "$raw"
    exit 1
fi
