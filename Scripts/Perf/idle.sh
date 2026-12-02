#!/bin/zsh
set -euo pipefail

udid=$1
label=$2
root=${0:a:h:h:h}
bundle=$root/.local/perf/${label//[^A-Za-z0-9]/-}-idle.xcresult

load=$(sysctl -n vm.loadavg | awk '{print $2}')
cores=$(sysctl -n hw.ncpu)
if (( load > cores / 2.0 )); then
    echo "load $load on $cores cores, too busy to measure" >&2
    exit 1
fi

cd $root
xcodebuild build-for-testing -project Aletheia.xcodeproj -scheme Demos \
    -destination id=$udid -derivedDataPath .local/dd-idle -quiet

rm -rf $bundle
xcodebuild test-without-building -project Aletheia.xcodeproj -scheme Demos \
    -destination id=$udid -derivedDataPath .local/dd-idle \
    -only-testing:Demos/IdleCPU -parallel-testing-enabled NO \
    -resultBundlePath $bundle || true

python3 perf/scripts/collect.py --label "$label-idle" --load $load $bundle
