#!/bin/sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$here")
lock=$root/runtime.lock.json
real_cache=$HOME/Library/Caches/Aletheia/runtimes
mirror=https://runtime.invalid

fail() {
  echo "tooling-test: $1" >&2
  exit 1
}

readme=$(dirname "$root")/Scripts/README.md
for script in $(git -C "$root" ls-files '*.sh'); do
  grep -qF "MihonRuntime/$script" "$readme" || fail "Scripts/README.md does not name MihonRuntime/$script"
done

for entry in $(jq -r '.files[] | "\(.sha256)/\(.path)"' "$lock"); do
  [ -f "$real_cache/$entry" ] || { echo "tooling-test: no warm runtime cache; run MihonRuntime/fetch-runtime.sh" >&2; exit 1; }
done

sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT HUP INT TERM

sandbox_new() {
  mkdir -p "$sandbox/$1/home" "$sandbox/$1/MihonRuntime" "$sandbox/$1/bin"
  cp "$root/fetch-runtime.sh" "$root/check-runtime.sh" "$lock" "$sandbox/$1/MihonRuntime/"
}

sandbox_warm() {
  cache=$sandbox/$1/home/Library/Caches/Aletheia/runtimes
  mkdir -p "$cache"
  cp -R "$real_cache/." "$cache/"
}

run_script() {
  HOME="$1/home" RUNTIME_BASE="$mirror" PATH="$1/bin:$PATH" sh "$1/MihonRuntime/$2" > "$sandbox/out" 2> "$sandbox/err"
}

sb=$sandbox/warm
sandbox_new warm
sandbox_warm warm

if run_script "$sb" fetch-runtime.sh; then code=0; else code=$?; fi
[ "$code" = 0 ] || fail "warm fetch exited $code"
[ "$(tail -n 1 "$sandbox/out")" = "fetch-runtime: runtime installed" ] || fail "warm fetch did not install the runtime"
[ -d "$sb/MihonRuntime/out/openj9/AletheiaJVM-OpenJ9.xcframework" ] || fail "warm fetch did not extract the xcframework"
[ -d "$sb/MihonRuntime/out/openj9/embedded" ] || fail "warm fetch did not extract the embedded runtime"

if run_script "$sb" fetch-runtime.sh; then code=0; else code=$?; fi
[ "$code" = 0 ] || fail "repeat fetch exited $code"
[ "$(tail -n 1 "$sandbox/out")" = "fetch-runtime: runtime up to date" ] || fail "repeat fetch was not up to date"

if run_script "$sb" check-runtime.sh; then code=0; else code=$?; fi
[ "$code" = 0 ] || fail "check failed on a complete install"

rm -rf "$sb/MihonRuntime/out/openj9/embedded"
if run_script "$sb" check-runtime.sh; then code=0; else code=$?; fi
[ "$code" = 1 ] || fail "check exited $code with a missing runtime"
cat "$sandbox/out" "$sandbox/err" > "$sandbox/combined"
grep -q 'error: JVM runtime missing or stale; run MihonRuntime/fetch-runtime.sh' "$sandbox/combined" || fail "check did not report the missing runtime"

sb=$sandbox/cold
sandbox_new cold
mkdir -p "$sb/home/Library/Caches/Aletheia/runtimes"
if run_script "$sb" fetch-runtime.sh; then code=0; else code=$?; fi
[ "$code" = 1 ] || fail "cold fetch exited $code"
grep -q 'download failed' "$sandbox/err" || fail "cold fetch did not report the download failure"

sb=$sandbox/corrupt
sandbox_new corrupt
sandbox_warm corrupt
emb=$(jq -r '.files[] | select(.path == "embedded.tar.xz") | .sha256' "$lock")
printf '\000' >> "$sb/home/Library/Caches/Aletheia/runtimes/$emb/embedded.tar.xz"
if run_script "$sb" fetch-runtime.sh; then code=0; else code=$?; fi
[ "$code" = 1 ] || fail "corrupt fetch exited $code"
grep -q 'does not match the lock' "$sandbox/err" || fail "corrupt fetch did not report the bad archive"

sb=$sandbox/partial
sandbox_new partial
mkdir -p "$sb/home/Library/Caches/Aletheia/runtimes"
printf '%s\n' '#!/bin/sh' 'while [ $# -gt 0 ]; do' '  if [ "$1" = -o ]; then printf partial > "$2"; fi' '  shift' 'done' 'exit 22' > "$sb/bin/curl"
chmod +x "$sb/bin/curl"
if run_script "$sb" fetch-runtime.sh; then code=0; else code=$?; fi
[ "$code" = 1 ] || fail "partial fetch exited $code"
grep -q 'download failed' "$sandbox/err" || fail "partial fetch did not report the download failure"
[ -z "$(find "$sb/home/Library/Caches/Aletheia/runtimes" -name '*.part.*')" ] || fail "failed download left a .part file"

sb=$sandbox/noextract
sandbox_new noextract
sandbox_warm noextract
jq '.files[0].extracts = ""' "$sb/MihonRuntime/runtime.lock.json" > "$sb/lock.json"
mv "$sb/lock.json" "$sb/MihonRuntime/runtime.lock.json"
mkdir -p "$sb/MihonRuntime/out/openj9"
: > "$sb/MihonRuntime/out/openj9/keep"
if run_script "$sb" fetch-runtime.sh; then code=0; else code=$?; fi
[ "$code" = 1 ] || fail "empty extracts fetch exited $code"
grep -q 'lock entry has no extracts' "$sandbox/err" || fail "empty extracts lock was not rejected"
[ -f "$sb/MihonRuntime/out/openj9/keep" ] || fail "empty extracts lock deleted the runtime directory"

echo "tooling-test: ok"
