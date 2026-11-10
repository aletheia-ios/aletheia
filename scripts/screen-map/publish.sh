#!/bin/zsh
set -euo pipefail

repo=${0:A:h:h:h}
shots=${1:-$repo/.local/screen-map/shots}
web=${SCREEN_MAP_WEB:-/Users/admin/Repositories/web/src/assets/screens}
vault=${SCREEN_MAP_VAULT:-/Volumes/docker/lab/kb/aletheia/apps/ios/navigation/screen-map/shots}
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT

pngs=("$shots"/*.png(N))
(( $#pngs )) || { print -u2 "no PNGs in $shots"; exit 1 }

for png in $pngs; do
  sips --resampleWidth 600 "$png" --out "$stage/${png:t}" >/dev/null
done

for destination in "$web" "$vault"; do
  mkdir -p "$destination"
  cp "$stage"/*.png "$destination/"
  print "published $#pngs PNGs to $destination"
done
