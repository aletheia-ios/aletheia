#!/bin/zsh
# runs the Performance target on one device and records the medians with collect.py
# usage: Scripts/Perf/run.sh <udid> <label> [tracker-series]
set -euo pipefail

udid=$1
label=$2
tracker_series=${3:-}
root=${0:a:h:h:h}
bundle=$root/.local/perf/${label//[^A-Za-z0-9]/-}.xcresult

load=$(sysctl -n vm.loadavg | awk '{print $2}')
cores=$(sysctl -n hw.ncpu)
if (( load > cores / 2.0 )); then
    echo "load $load on $cores cores, too busy to measure" >&2
    exit 1
fi

cd $root
xcodebuild build-for-testing -project Aletheia.xcodeproj -scheme Performance \
    -destination id=$udid -derivedDataPath .local/dd-perf -quiet

rm -rf $bundle
# xcodebuild hands TEST_RUNNER_* to the test process with the prefix stripped
# a failing test still writes metrics, so collect.py decides pass or fail
TEST_RUNNER_PERF_TRACKER_SERIES=$tracker_series \
    xcodebuild test-without-building -project Aletheia.xcodeproj -scheme Performance \
    -destination id=$udid -derivedDataPath .local/dd-perf -parallel-testing-enabled NO \
    -resultBundlePath $bundle || true

python3 Scripts/Perf/collect.py --label $label --load $load $bundle
