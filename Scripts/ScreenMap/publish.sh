#!/bin/zsh
# resizes screen map shots to 600 px wide and copies them to every destination that is set
# usage: Scripts/ScreenMap/publish.sh [shots-folder]
# settings: SCREEN_MAP_WEB and SCREEN_MAP_VAULT, at least one, see Scripts/scripts.env.example
set -euo pipefail
source "${0:A:h:h}/lib.sh"

shots=${1:-$repo/.local/screen-map/shots}
destinations=(${SCREEN_MAP_WEB:-} ${SCREEN_MAP_VAULT:-})
(( $#destinations )) || usage

pngs=("$shots"/*.png(N))
(( $#pngs )) || die "no PNGs in $shots"

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT

for png in $pngs; do
  sips --resampleWidth 600 "$png" --out "$stage/${png:t}" >/dev/null
done

for destination in $destinations; do
  mkdir -p "$destination"
  cp "$stage"/*.png "$destination/"
  print "published $#pngs PNGs to $destination"
done
