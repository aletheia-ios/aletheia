#!/bin/sh
# Ratchet: no new per-frame TimelineView(.animation ...) in the app.
#
# A TimelineView on .animation re-evaluates its SwiftUI body every frame, so even a
# cheap .offset inside it keeps the whole graph updating (12-17% idle CPU for a
# drifting strip, 0.80% once the motion moved to Core Animation). Continuous decorative
# motion belongs in Core Animation: CAKeyframeAnimation / CABasicAnimation on a layer
# (see Aletheia/Screens/Sources/Home/SourceHero.swift). The one kept site is ShimmerModifier,
# which masks arbitrary SwiftUI content at about 50 call sites, is transient (only while
# loading) and is paused off screen. If a per-frame timeline is truly needed, raise max
# here in the same change, with a measured justification.
# Measure idle CPU with 'Scripts/Perf/idle.sh <udid> <label>', which writes
# Scripts/Perf/Results/<date>-<label>-idle.json (the label is lowercased, with other
# characters as dashes). Compare its CPU Time medians with the committed
# Scripts/Perf/Results/2026-12-02-before-idle.json.

max=1
count=$(grep -rE 'TimelineView\(\.animation' Aletheia --include='*.swift' | wc -l | tr -d ' ')

if [ "$count" -gt "$max" ]; then
    echo "animation timelines: $count TimelineView(.animation...) sites, the limit is $max."
    echo "A per-frame TimelineView keeps SwiftUI updating the graph every frame. Drive continuous"
    echo "decorative motion with Core Animation keyframe animations instead (see"
    echo "Aletheia/Screens/Sources/Home/SourceHero.swift), and measure idle CPU with Scripts/Perf/idle.sh."
    grep -rnE 'TimelineView\(\.animation' Aletheia --include='*.swift'
    exit 1
fi
