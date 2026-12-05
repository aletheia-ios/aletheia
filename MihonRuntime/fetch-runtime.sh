#!/bin/sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
lock=$here/runtime.lock.json
dest=$here/out/openj9
cache=$HOME/Library/Caches/Aletheia/runtimes

fail() {
  echo "fetch-runtime: $1" >&2
  exit 1
}

[ -f "$lock" ] || fail "missing $lock"

mkdir -p "$dest"
changed=0
part=
trap '[ -z "$part" ] || rm -f "$part"' EXIT HUP INT TERM

for i in $(jq -r '.files | keys[]' "$lock"); do
  path=$(jq -r ".files[$i].path" "$lock")
  sha=$(jq -r ".files[$i].sha256" "$lock")
  url=$(jq -r ".files[$i].url" "$lock")
  extracts_dir=$(jq -r ".files[$i].extracts // empty" "$lock")
  file=$cache/$sha/$path
  [ -n "$extracts_dir" ] || fail "lock entry has no extracts: $path"

  if [ -n "${RUNTIME_BASE:-}" ]; then
    url=${RUNTIME_BASE%/}/$path
  fi

  if [ -f "$file" ] && [ "$(shasum -a 256 "$file" | cut -d' ' -f1)" != "$sha" ]; then
    fail "cached archive does not match the lock: $file (delete it and run again)"
  fi

  if [ ! -f "$file" ]; then
    mkdir -p "$cache/$sha"
    part=$file.part.$$
    curl -fsSL --retry 3 -o "$part" "$url" || fail "download failed: $url"
    [ "$(shasum -a 256 "$part" | cut -d' ' -f1)" = "$sha" ] || fail "sha256 mismatch for $path"
    mv "$part" "$file"
    part=
  fi

  if [ -d "$dest/$extracts_dir" ] && [ "$(cat "$dest/.extracted-$extracts_dir" 2>/dev/null)" = "$sha" ]; then
    continue
  fi

  rm -rf "${dest:?}/$extracts_dir"
  tar -xJf "$file" -C "$dest" || fail "extract failed for $path"
  echo "$sha" > "$dest/.extracted-$extracts_dir"
  changed=1
done

{ shasum -a 256 "$lock" | cut -d' ' -f1; jq -r '.files[].sha256' "$lock"; } > "$dest/runtime.lock.sha256"

[ "$changed" = 1 ] && echo "fetch-runtime: runtime installed" || echo "fetch-runtime: runtime up to date"
