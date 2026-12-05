#!/bin/sh

here=$(cd "$(dirname "$0")" && pwd)
lock=$here/runtime.lock.json
dest=$here/out/openj9

expected=$({ shasum -a 256 "$lock" | cut -d' ' -f1; jq -r '.files[].sha256' "$lock"; } 2>/dev/null)

if [ "$expected" = "$(cat "$dest/runtime.lock.sha256" 2>/dev/null)" ] \
  && [ -d "$dest/AletheiaJVM-OpenJ9.xcframework" ] && [ -d "$dest/embedded" ]; then
  exit 0
fi

echo "error: JVM runtime missing or stale; run MihonRuntime/fetch-runtime.sh"
exit 1
