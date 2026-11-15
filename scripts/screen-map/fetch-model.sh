#!/bin/zsh
set -euo pipefail

manifest_url="https://assets.aletheia.moe/models/v4/manifest.json"
models=${SCREEN_MAP_MODELS:-$HOME/Library/Developer/AletheiaSeed/models/v4}

manifest=$(curl -fsS "$manifest_url")
version=$(jq -r .version <<<"$manifest")
base=$(jq -r .base <<<"$manifest")
root="$models/$version/v4.mlpackage"

jq -r '.files[] | [.path, .bytes, .sha256] | @tsv' <<<"$manifest" | while IFS=$'\t' read -r rel bytes sha; do
  file="$root/$rel"
  if [[ -f "$file" && $(shasum -a 256 "$file" | awk '{print $1}') == "$sha" ]]; then
    continue
  fi

  mkdir -p "${file:h}"
  curl -fS --retry 3 -C - -o "$file" "$base$rel"
  [[ $(shasum -a 256 "$file" | awk '{print $1}') == "$sha" ]] || { print -u2 "sha256 mismatch: $rel"; rm -f "$file"; exit 1 }
done

print "v4 $version in $models/$version"
