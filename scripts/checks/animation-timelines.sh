#!/bin/sh
# Ratchet: no new per-frame TimelineView(.animation ...) in the app.
#
# A TimelineView on .animation re-evaluates its SwiftUI body every frame, so even a
# cheap .offset inside it keeps the whole graph updating (ALE-4: 12-17% idle CPU for a
# drifting strip, 0.80% once the motion moved to Core Animation). Continuous decorative
# motion belongs in the render server: CAKeyframeAnimation / CABasicAnimation on a layer
# (see Screens/Sources/Home/SourceHero.swift). If a per-frame timeline is truly needed,
# lower the count here and raise it in the same change with a measured justification.

max=6
count=$(grep -rE 'TimelineView\(\.animation' Aletheia --include='*.swift' | wc -l | tr -d ' ')

if [ "$count" -gt "$max" ]; then
    echo "animation timelines: $count TimelineView(.animation...) sites, the limit is $max."
    echo "A per-frame TimelineView keeps SwiftUI updating the graph every frame. Drive continuous"
    echo "decorative motion with Core Animation keyframe animations instead (see"
    echo "Aletheia/Screens/Sources/Home/SourceHero.swift), and measure idle CPU with perf/."
    grep -rnE 'TimelineView\(\.animation' Aletheia --include='*.swift'
    exit 1
fi
