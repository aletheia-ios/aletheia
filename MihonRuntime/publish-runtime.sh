#!/bin/sh
# usage: publish-runtime.sh <version-folder>
# builds the archives, lockfile and pointer from out/openj9, then uploads them to R2 with the rclone
# remote named r2. RCLONE_DRY=1 prints the rclone commands instead of running them.
# an aborted upload can leave parts behind: rclone backend list-multipart-uploads r2:aletheia-assets
set -eu

[ $# -eq 1 ] || { echo "usage: publish-runtime.sh <version-folder>" >&2; exit 2; }

version=$1
here=$(cd "$(dirname "$0")" && pwd)
src=$here/out/openj9
out=$here/.build/publish/$version
bucket=r2:aletheia-assets/runtimes/jvm
base=https://assets.aletheia.moe/runtimes/jvm/$version/
immutable='Cache-Control: public, max-age=31536000, immutable'
XZ=${XZ:-xz}
command -v "$XZ" > /dev/null || { echo "publish-runtime: xz not found, set XZ" >&2; exit 1; }

run() {
  if [ "${RCLONE_DRY:-}" = 1 ]; then
    echo "rclone $*"
  else
    rclone "$@"
  fi
}

pack() {
  [ -f "$out/$1.tar.xz" ] && return 0
  [ -d "$src/$2" ] || { echo "missing $src/$2" >&2; exit 1; }
  tar --no-xattrs --no-mac-metadata -C "$src" -cf - "$2" | "$XZ" -9 -T0 > "$out/$1.tar.xz.part"
  mv "$out/$1.tar.xz.part" "$out/$1.tar.xz"
}

mkdir -p "$out"
pack xcframework AletheiaJVM-OpenJ9.xcframework
pack embedded embedded

entry() {
  bytes=$(wc -c < "$out/$1.tar.xz" | tr -d ' ')
  sha=$(shasum -a 256 "$out/$1.tar.xz" | cut -d' ' -f1)
  jq -n --arg path "$1.tar.xz" --argjson bytes "$bytes" --arg sha "$sha" --arg url "$base$1.tar.xz" --arg extracts "$2" \
    '{path: $path, url: $url, bytes: $bytes, sha256: $sha, extracts: $extracts}'
}

x=$(entry xcframework AletheiaJVM-OpenJ9.xcframework)
e=$(entry embedded embedded)

jq -n --arg version "$version" --arg base "$base" --argjson x "$x" --argjson e "$e" \
  '{version: $version, base: $base, files: [$x, $e]}' > "$out/runtime.lock.json"
jq -n --arg version "$version" --arg base "$base" --argjson x "$x" --argjson e "$e" \
  '{version: $version, base: $base, files: [$x, $e] | map({path, bytes, sha256}), contract: "1"}' > "$out/manifest.json"
cp "$out/runtime.lock.json" "$here/runtime.lock.json"

if [ -n "$(run lsf "$bucket/$version/" 2>/dev/null)" ] && [ "${RCLONE_DRY:-}" != 1 ]; then
  echo "$version already exists in the bucket; published bytes are never replaced" >&2
  exit 1
fi

for name in xcframework embedded; do
  run copyto "$out/$name.tar.xz" "$bucket/$version/$name.tar.xz" \
    --s3-no-check-bucket --header-upload "$immutable" --header-upload 'Content-Type: application/octet-stream'
done

run check --download "$out" "$bucket/$version" --include '*.tar.xz'

run copyto "$out/manifest.json" "$bucket/manifest.json" \
  --s3-no-check-bucket --header-upload 'Cache-Control: max-age=300' --header-upload 'Content-Type: application/json'

echo "published $version; commit MihonRuntime/runtime.lock.json"
