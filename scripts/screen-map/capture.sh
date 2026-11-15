#!/bin/zsh
set -euo pipefail

BUNDLE="moe.aletheia"
SCHEME="Demos"
SOURCE_SIM=${SCREEN_MAP_SOURCE_SIM:-Aletheia Golden}

repo=${0:A:h:h:h}
nodes=${SCREEN_MAP_NODES:-$repo/Demos/ScreenMap/screens.json}
seed=${SCREEN_MAP_SEED:-$HOME/Library/Developer/AletheiaSeed/demo}
name=${SCREEN_MAP_SIM:-aletheia-screen-map}
packages=${SCREEN_MAP_PACKAGES:-$HOME/Repositories/sources/dist/packages}
extra_sources=(moe.aletheia.mangakatana)
shots="$repo/.local/screen-map/shots"
derived=${SCREEN_MAP_DERIVED:-$repo/.local/dd}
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
xcrun simctl spawn "$id" notifyutil -s com.apple.BiometricKit.enrollmentChanged 1
xcrun simctl spawn "$id" notifyutil -p com.apple.BiometricKit.enrollmentChanged
xcrun simctl ui "$id" appearance dark
xcrun simctl ui "$id" content_size large
xcrun simctl status_bar "$id" override \
  --time "9:41" --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiMode active --wifiBars 3 \
  --dataNetwork wifi

if [[ -n "${SCREEN_MAP_KEYBOARD:-}" ]]; then
  shown=false
  [[ "$SCREEN_MAP_KEYBOARD" != 0 ]] || shown=true
  xcrun simctl spawn "$id" defaults write com.apple.keyboard.preferences HardwareKeyboardLastSeen -bool $shown
  xcrun simctl spawn "$id" defaults write com.apple.keyboard.preferences AutomaticMinimizationEnabled -bool $shown
fi

[[ -n "${SCREEN_MAP_NO_BUILD:-}" ]] ||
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

models=${SCREEN_MAP_MODELS:-$HOME/Library/Developer/AletheiaSeed/models/v4}
model=("$models"/[0-9]*(N/[-1]))
if [[ -n "$model" ]]; then
  packages="$demo/../RecommendationModels/v4/packages"
  rm -rf "$packages" "$demo/../RecommendationModels/v4"/*.mlmodelc(N)
  mkdir -p "$packages"
  rsync -a "$model" "$packages/"
  if [[ -d "$models/compiled" ]]; then
    rsync -a "$models/compiled"/*.mlmodelc "$demo/../RecommendationModels/v4/"
    rsync -a "$models/compiled/search" "$packages/${model:t}/"
  fi
else
  print -u2 "no v4 model in $models - run fetch-model.sh; recommendation flows will fail"
fi
rm -f "$demo/../RecommendationModels/v4/picked-rails.json" "$data/Library/Caches/picked-for-you.json"

home=$(xcrun simctl getenv "$id" HOME)
for dir in "$home"/Containers/Shared/AppGroup/*(N/); do
  [[ $(plutil -extract MCMMetadataIdentifier raw "$dir/.com.apple.mobile_container_manager.metadata.plist" 2>/dev/null) == group.com.apple.FileProvider.LocalStorage ]] || continue
  rm -rf "$dir/File Provider Storage"
  mkdir -p "$dir/File Provider Storage"
  cp "$seed/library.althbackup" "$dir/File Provider Storage/demo-library.althbackup"
  python3 "$repo/scripts/screen-map/drift_backups.py" "$seed/library.althbackup" "$dir/File Provider Storage"
done

classes=()
if [[ "$target" == */* ]]; then
  classes=(${target%%/*})
elif [[ "$target" == all ]]; then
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
[[ "$target" != */* ]] || only=(-only-testing:"$SCHEME/$target")

xcrun simctl terminate "$id" "$BUNDLE" 2>/dev/null || true
for class in $classes; do
  case $class in
    ScreenMapStatePhotosSaved*) xcrun simctl privacy "$id" grant photos "$BUNDLE" ;;
    ScreenMapPhotos*) xcrun simctl privacy "$id" reset photos "$BUNDLE" ;;
  esac
done

mkdir -p "$shots" "$repo/.local/screen-map/results"
results="$repo/.local/screen-map/results/${target//\//-}-${name}-$(date +%Y%m%d-%H%M%S).xcresult"
marker=$(mktemp)
recorder=

stop_recorder() {
  [[ -n "$recorder" ]] || return 0
  kill -INT $recorder 2>/dev/null || true
  wait $recorder 2>/dev/null || true
  recorder=
}

trap 'stop_recorder; rm -f "$marker"' EXIT
trap 'exit 130' INT TERM
code=0

quiet=(-quiet)
if [[ -n "${SCREEN_MAP_CLIP:-}" ]]; then
  quiet=()
  mkdir -p "$SCREEN_MAP_CLIP"
  rm -f "$SCREEN_MAP_CLIP"/{take.mp4,rolling,recorder.log}

  pkill -INT -f "simctl io $id recordVideo" || true
  while pgrep -f "simctl io $id recordVideo" >/dev/null; do :; done

  xcrun simctl io "$id" recordVideo --codec h264 --force "$SCREEN_MAP_CLIP/take.mp4" 2> "$SCREEN_MAP_CLIP/recorder.log" &
  recorder=$!

  while kill -0 $recorder 2>/dev/null && ! grep -q "Recording started" "$SCREEN_MAP_CLIP/recorder.log"; do :; done

  if ! grep -q "Recording started" "$SCREEN_MAP_CLIP/recorder.log"; then
    recorder=
    print -u2 "recorder did not start:"
    cat "$SCREEN_MAP_CLIP/recorder.log" >&2
    exit 1
  fi

  zmodload zsh/datetime
  print "$EPOCHREALTIME" > "$SCREEN_MAP_CLIP/rolling"
fi

TEST_RUNNER_SCREEN_MAP_OUT="$shots" TEST_RUNNER_SCREEN_MAP_NODES="$nodes" \
  TEST_RUNNER_SCREEN_MAP_DEMO="${SCREEN_MAP_DEMO:-replay}" \
  xcodebuild test-without-building \
    -project "$repo/Aletheia.xcodeproj" -scheme "$SCHEME" \
    -destination "id=$id" -derivedDataPath "$derived" \
    -resultBundlePath "$results" -parallel-testing-enabled NO $only $quiet |
  tee ${SCREEN_MAP_CLIP:+"$SCREEN_MAP_CLIP/steps.log"} || code=$?

stop_recorder

[[ -n "${SCREEN_MAP_NO_STAMP:-}" ]] ||
  SCREEN_MAP_NODES="$nodes" python3 "$repo/scripts/screen-map/stamp.py" "$shots" --since "$marker"

print "shots in $shots"
print "results in $results"
exit $code
