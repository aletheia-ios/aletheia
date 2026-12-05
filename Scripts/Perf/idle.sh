#!/bin/zsh
# Measures app CPU time while idle, one IdleCPU test per screen scenario on a simulator.
# usage: Scripts/Perf/idle.sh <udid> <label>
# Writes the test logs to .local/perf and the collected metrics to Scripts/Perf/Results/<date>-<label>-idle.json.
set -euo pipefail

if (( $# != 2 )); then
    echo "usage: idle.sh <udid> <label>" >&2
    exit 2
fi

udid=$1
label=$2
root=${0:a:h:h:h}

load=$(sysctl -n vm.loadavg | awk '{print $2}')
cores=$(sysctl -n hw.ncpu)
if (( load > cores / 2.0 )); then
    echo "load $load on $cores cores, too busy to measure" >&2
    exit 1
fi

name=$(xcrun simctl list devices -j |
    jq -r --arg u "$udid" 'first(.devices[][] | select(.udid == $u) | .name) // empty')
if [[ -z "$name" ]]; then
    echo "no simulator $udid" >&2
    exit 1
fi

tests=($(grep -oE 'func test[A-Za-z0-9]+' $root/Demos/IdleCPU.swift | awk '{print $2}'))
slug=${label//[^A-Za-z0-9]/-}
mkdir -p $root/.local/perf
bundles=()
failed=()

cd $root
for i in {1..$#tests}; do
    test=$tests[i]
    envs=(SCREEN_MAP_SIM="$name" SCREEN_MAP_DERIVED="$root/.local/dd-idle" SCREEN_MAP_NO_STAMP=1)
    (( i > 1 )) && envs+=(SCREEN_MAP_NO_BUILD=1)
    log=$root/.local/perf/$slug-idle-$test.log
    env "${envs[@]}" $root/scripts/screen-map/capture.sh "IdleCPU/$test" 2>&1 | tee $log || failed+=($test)
    bundle=$(awk '/^results in /{print $3}' $log)
    if [[ -n "$bundle" && -d "$bundle" ]]; then
        bundles+=("$bundle")
    fi
done

collect_status=0
python3 Scripts/Perf/collect.py --label "$label-idle" --load $load "${bundles[@]}" || collect_status=$?

if (( $#failed )); then
    echo "failed: ${failed[*]}" >&2
    exit 1
fi
exit $collect_status
