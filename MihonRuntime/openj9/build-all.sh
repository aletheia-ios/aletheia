#!/bin/sh
# runs the oneechan-runtime OpenJ9 builds; the iOS builds start after the macOS configure succeeded
# PACKAGE_ONLY=1 skips the builds and only packages the jre and copies the host jar
set -eu
here=$(cd "$(dirname "$0")" && pwd)
logs="$here/../out/openj9/logs"
dir=${ONEECHAN_RUNTIME_DIR:-$here/../.build/oneechan-runtime/jvm-ios}
spec="$dir/work/openj9-jdk21/build/macosx-aarch64-openj9-release/spec.gmk"
[ -f "$here/../out/host/oneechan-host.jar" ] || { echo "run host/build-host.sh first" >&2; exit 1; }
mkdir -p "$logs"
cd "$dir"

if [ -z "${PACKAGE_ONLY:-}" ]; then
    rm -f "$spec"
    ./build-openj9-macos.sh > "$logs/macos.log" 2>&1 & m=$!

    while [ ! -f "$spec" ]; do
        if ! kill -0 $m 2>/dev/null; then
            echo "macos configure failed" >&2
            exit 1
        fi

        sleep 5
    done

    ./build-openj9-ios.sh iphonesimulator > "$logs/ios-sim.log" 2>&1 & s=$!
    ./build-openj9-ios.sh iphoneos > "$logs/ios-device.log" 2>&1 & d=$!
    wait $m; echo "macos done $?"
    wait $s; echo "sim done $?"
    wait $d; echo "device done $?"
fi

# modules the host loads (measured with -verbose:class) plus their dependencies, jdk.localedata cut to the locales extensions parse dates in
locales=en,ar,de,es,fr,id,it,ja,ko,pl,pt,ru,th,tr,vi,zh
# package.sh only re-links the jre when its module list changes; JLINK_EXTRA is not part of that stamp
rm -f "$here/../out/openj9/embedded/jre.modules"
MODULES=$(cat "$here/../host/modules.txt") JLINK_EXTRA="--compress=1 --include-locales=$locales" EMBEDDED_DIR="$here/../out/openj9/embedded" ./package.sh > "$logs/package.log" 2>&1
cp "$here/../out/host/oneechan-host.jar" "$here/../out/openj9/embedded/host/oneechan-host.jar"
echo all done
