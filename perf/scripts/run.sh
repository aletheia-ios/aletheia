#!/bin/zsh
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
xcodebuild build-for-testing -project aletheia.xcodeproj -scheme aletheiaPerf \
    -destination id=$udid -derivedDataPath .local/dd-perf -quiet

rm -rf $bundle
TEST_RUNNER_PERF_TRACKER_SERIES=$tracker_series \
    xcodebuild test-without-building -project aletheia.xcodeproj -scheme aletheiaPerf \
    -destination id=$udid -derivedDataPath .local/dd-perf -parallel-testing-enabled NO \
    -resultBundlePath $bundle || true

python3 perf/scripts/collect.py --label $label --load $load $bundle
