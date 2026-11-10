#!/bin/zsh
set -euo pipefail

BUNDLE="moe.aletheia"
SCHEME="Demos"
SOURCE_SIM="Aletheia Golden"

repo=${0:A:h:h:h}
common=$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)
nodes=${SCREEN_MAP_NODES:-${common:h}/.local/screen-map/screens.json}
seed=${SCREEN_MAP_SEED:-$HOME/Library/Developer/AletheiaSeed/demo}
name=${SCREEN_MAP_SIM:-aletheia-screen-map}
packages=${SCREEN_MAP_PACKAGES:-$HOME/Repositories/sources/dist/packages}
extra_sources=(moe.aletheia.mangakatana)
shots="$repo/.local/screen-map/shots"
derived="$repo/.local/dd"
target="${1:-}"

[[ -n "$target" ]] || { sed -n '2,7p' "$0"; exit 1 }
[[ -f "$nodes" ]] || { print -u2 "no screens.json at $nodes"; exit 1 }
[[ -d "$seed/store" ]] || { print -u2 "no demo seed at $seed"; exit 1 }

udid() {
  xcrun simctl list devices -j |
    jq -r --arg n "$1" 'first(.devices[][] | select(.name == $n) | .udid) // empty'
}

id=$(udid "$name")
if [[ -z "$id" ]]; then
  source=$(udid "$SOURCE_SIM")
  [[ -n "$source" ]] || { print -u2 "no $SOURCE_SIM simulator to clone"; exit 1 }
  xcrun simctl shutdown "$source" 2>/dev/null || true
  id=$(xcrun simctl clone "$source" "$name")
fi

xcrun simctl bootstatus "$id" -b >/dev/null
xcrun simctl ui "$id" appearance dark
xcrun simctl ui "$id" content_size large
xcrun simctl status_bar "$id" override \
  --time "9:41" --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiMode active --wifiBars 3 \
  --dataNetwork wifi

xcodebuild build-for-testing \
  -project "$repo/Aletheia.xcodeproj" -scheme "$SCHEME" \
  -destination "id=$id" -derivedDataPath "$derived" -quiet

[[ "$target" != build ]] || exit 0

for app in "$derived"/Build/Products/Debug-iphonesimulator/*.app(N); do
  xcrun simctl install "$id" "$app"
done

group=$(xcrun simctl get_app_container "$id" "$BUNDLE" groups | awk -F'\t' '/group.moe.aletheia/ {print $2}')
for slug in $extra_sources; do
  package=("$packages/$slug"-v*.althsource(N[-1]))
  [[ -e "$group/Sources/$slug" || -z "$package" ]] && continue
  hash=$(shasum -a 256 "$package" | awk '{print $1}')
  folder="$group/Sources/$slug/${hash[1,12]}"
  mkdir -p "$folder"
  unzip -qo "$package" -d "$folder"
  print -n "{\"listURL\":\"https://sources.aletheia.moe/main/index.json\",\"sha256\":\"$hash\",\"installedDate\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\",\"capabilities\":[]}" > "$folder/install.json"
done

xcrun simctl launch "$id" "$BUNDLE" >/dev/null
xcrun simctl terminate "$id" "$BUNDLE" 2>/dev/null || true
data=$(xcrun simctl get_app_container "$id" "$BUNDLE" data)

demo="$data/Library/Application Support/Demo"
mkdir -p "$demo"
rsync -a "$seed/store/" "$demo/"
cp "$seed/library.althbackup" "$seed/cities.json" "$demo/"

classes=()
if [[ "$target" == all ]]; then
  classes=($(grep -rhoE 'class ScreenMap\w+: ScreenMapCase' "$repo/Demos/ScreenMap" | awk '{print $2}' | tr -d ':'))
elif [[ "$target" == staged ]]; then
  classes=($(grep -rhoE 'class ScreenMap\w+Staged: ScreenMapCase' "$repo/Demos/ScreenMap" | awk '{print $2}' | tr -d ':'))
else
  prefix="ScreenMap${(C)target}"
  [[ "$target" != ScreenMap* ]] || prefix="$target"
  classes=($(grep -rhoE "class ${prefix}\w*: ScreenMapCase" "$repo/Demos/ScreenMap" | awk '{print $2}' | tr -d ':'))
fi
(( $#classes )) || { print -u2 "no flow classes for $target"; exit 1 }

only=()
for class in $classes; do only+=(-only-testing:"$SCHEME/$class"); done

mkdir -p "$shots"
TEST_RUNNER_SCREEN_MAP_OUT="$shots" TEST_RUNNER_SCREEN_MAP_NODES="$nodes" \
  TEST_RUNNER_SCREEN_MAP_DEMO="${SCREEN_MAP_DEMO:-replay}" \
  xcodebuild test-without-building \
    -project "$repo/Aletheia.xcodeproj" -scheme "$SCHEME" \
    -destination "id=$id" -derivedDataPath "$derived" \
    -parallel-testing-enabled NO $only -quiet

print "shots in $shots"
