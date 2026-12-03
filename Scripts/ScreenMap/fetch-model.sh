#!/bin/zsh
# downloads the current v4 recommendation model for screen map captures, skipping files that match
# usage: Scripts/ScreenMap/fetch-model.sh
# settings: SCREEN_MAP_MODELS, defaults to .local/models/v4
set -euo pipefail
source "${0:A:h:h}/lib.sh"

models=${SCREEN_MAP_MODELS:-$repo/.local/models/v4}
manifest=$(curl -fsS https://assets.aletheia.moe/models/v4/manifest.json)
version=$(jq -r .version <<<"$manifest")
base=$(jq -r .base <<<"$manifest")
root=$models/$version/v4.mlpackage

matches() {
  local file=$1 sha=$2
  [[ -f $file && $(shasum -a 256 "$file" | awk '{print $1}') == "$sha" ]]
}

jq -r '.files[] | [.path, .sha256] | @tsv' <<<"$manifest" | while IFS=$'\t' read -r relative sha; do
  file=$root/$relative
  matches "$file" "$sha" && continue

  mkdir -p "${file:h}"
  curl -fS --retry 3 -C - -o "$file" "$base$relative"
  matches "$file" "$sha" || { rm -f "$file"; die "sha256 mismatch: $relative" }
done

print "v4 $version in $models/$version"
