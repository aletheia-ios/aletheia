#!/bin/sh
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(dirname "$HERE")
PIN=4a414a02df2db4d678f2c92261688399add63a7d
SRC=${ONEECHAN_SRC:-$ROOT/.build/oneechan-runtime}
OUT=$ROOT/out
JDK=${JAVA_HOME:?set JAVA_HOME to a JDK 21}
MODULES=${JRE_MODULES:-java.base,java.logging,java.management,jdk.management,java.net.http,java.xml,jdk.unsupported,java.desktop}

if [ ! -d "$SRC/.git" ]; then
  git clone --no-hardlinks "${ONEECHAN_REMOTE:-https://github.com/leros1337/oneechan-runtime}" "$SRC"
fi

if [ -n "${ONEECHAN_SRC:-}" ]; then
  git -C "$SRC" diff --quiet && git -C "$SRC" diff --cached --quiet || { echo "ONEECHAN_SRC has local changes" >&2; exit 1; }
fi

git -C "$SRC" checkout -q -f "$PIN"
git -C "$SRC" clean -fdq -e .gradle -e build
git -C "$SRC" submodule update --init --recursive

for p in "$HERE"/patches/*.patch; do
  git -C "$SRC" apply "$p"
done

(cd "$SRC/extension-host" && ./gradlew --no-daemon :host-embedded:shadowJar)

for p in "$HERE"/patches/*.patch; do
  git -C "$SRC" apply -R "$p"
done

mkdir -p "$OUT/host"
cp "$SRC/extension-host/host-embedded/build/libs/oneechan-host-embedded.jar" "$OUT/host/"
"$HERE/shrink-jar.sh" "$OUT/host/oneechan-host-embedded.jar" "$OUT/host/oneechan-host.jar"

{
  echo "oneechan-runtime https://github.com/leros1337/oneechan-runtime"
  echo "commit $PIN"
  echo "proguard $("${PROGUARD:-proguard}" 2>&1 | head -1)"

  for p in "$HERE"/patches/*.patch; do
    echo "patch $(basename "$p")"
  done
} > "$OUT/host/SOURCE"

# a macOS image for the host probes and JNI tests, not the iOS jre (that one is built by openj9/build-all.sh from modules.txt)
# jlink writes the OpenJDK legal/ notices into each module directory; they ship with the image, so do not strip them
rm -rf "$OUT/jre"
"$JDK/bin/jlink" --add-modules "$MODULES" --strip-debug --no-header-files --no-man-pages \
  --output "$OUT/jre"
