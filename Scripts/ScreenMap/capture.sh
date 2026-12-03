#!/bin/zsh
# captures screen map shots by running the Demos target on a clone of a demo-ready simulator
# usage: Scripts/ScreenMap/capture.sh build|all|staged|<area>|<Class>[/<test>]
# settings: SCREEN_MAP_SEED and SCREEN_MAP_SOURCE_SIM, see Scripts/scripts.env.example
# SCREEN_MAP_CLIP=<dir> records the run, SCREEN_MAP_NO_BUILD=1 skips the build
# SCREEN_MAP_NO_STAMP=1 skips stamping screens.json
# SCREEN_MAP_KEYBOARD=1 shows the software keyboard, 0 hides it
set -euo pipefail
source "${0:A:h:h}/lib.sh"

app=moe.aletheia
scheme=Demos
extra_sources=(moe.aletheia.mangakatana)

target=${1:-}
simulator=${SCREEN_MAP_SIM:-aletheia-screen-map}
nodes=${SCREEN_MAP_NODES:-$repo/Demos/ScreenMap/screens.json}
derived=${SCREEN_MAP_DERIVED:-$repo/.local/dd}
models=${SCREEN_MAP_MODELS:-$repo/.local/models/v4}
shots=$repo/.local/screen-map/shots
results=$repo/.local/screen-map/results

id=
recorder=
marker=

check_settings() {
  [[ -n $target ]] || usage
  need SCREEN_MAP_SEED "the demo seed folder"
  need SCREEN_MAP_SOURCE_SIM "the demo-ready simulator to clone"
  [[ -f $nodes ]] || die "no screens.json at $nodes"
  [[ -d $SCREEN_MAP_SEED/store ]] || die "no demo seed at $SCREEN_MAP_SEED"
}

prepare_simulator() {
  id=$(simulator_id "$simulator")
  [[ -n $id ]] || id=$(clone_simulator "$SCREEN_MAP_SOURCE_SIM" "$simulator")

  xcrun simctl bootstatus "$id" -b >/dev/null
  # enrols face id so the app's face id locks can be unlocked
  xcrun simctl spawn "$id" notifyutil -s com.apple.BiometricKit.enrollmentChanged 1
  xcrun simctl spawn "$id" notifyutil -p com.apple.BiometricKit.enrollmentChanged
  xcrun simctl ui "$id" content_size large
  dress_simulator "$id"
  set_keyboard
}

set_keyboard() {
  [[ -n ${SCREEN_MAP_KEYBOARD:-} ]] || return 0

  # the simulator hides its software keyboard once it has seen a hardware one
  local hardware_seen=true
  [[ $SCREEN_MAP_KEYBOARD == 0 ]] || hardware_seen=false

  local preferences=com.apple.keyboard.preferences
  xcrun simctl spawn "$id" defaults write $preferences HardwareKeyboardLastSeen -bool $hardware_seen
  xcrun simctl spawn "$id" defaults write $preferences AutomaticMinimizationEnabled -bool $hardware_seen
}

build() {
  [[ -z ${SCREEN_MAP_NO_BUILD:-} ]] || return 0
  xcodebuild build-for-testing \
    -project "$repo/Aletheia.xcodeproj" -scheme $scheme \
    -destination "id=$id" -derivedDataPath "$derived" -quiet
}

install_apps() {
  local built
  for built in "$derived"/Build/Products/Debug-iphonesimulator/*.app(N); do
    xcrun simctl install "$id" "$built"
  done
}

install_extra_sources() {
  [[ -n ${SCREEN_MAP_PACKAGES:-} ]] || return 0

  local group=$(xcrun simctl get_app_container "$id" $app groups | awk -F'\t' '/group.moe.aletheia/ {print $2}')
  local slug package hash folder installed

  for slug in $extra_sources; do
    package=("$SCREEN_MAP_PACKAGES/$slug"-v*.althsource(N[-1]))
    [[ -n $package && ! -e $group/Sources/$slug ]] || continue

    # must match SourceInstaller.swift: Sources/<slug>/<first 12 of sha256>/install.json
    hash=$(shasum -a 256 "$package" | awk '{print $1}')
    folder=$group/Sources/$slug/${hash[1,12]}
    installed=$(date -u +%Y-%m-%dT%H:%M:%SZ)

    mkdir -p "$folder"
    unzip -qo "$package" -d "$folder"
    jq -n --arg sha256 "$hash" --arg installed "$installed" \
      '{listURL: "https://sources.aletheia.moe/main/index.json", sha256: $sha256, installedDate: $installed, capabilities: []}' \
      > "$folder/install.json"
  done
}

seed_app_data() {
  xcrun simctl launch "$id" $app >/dev/null
  xcrun simctl terminate "$id" $app 2>/dev/null || true

  local data=$(xcrun simctl get_app_container "$id" $app data)
  local demo="$data/Library/Application Support/Demo"

  mkdir -p "$demo"
  rsync -a "$SCREEN_MAP_SEED/store/" "$demo/"
  cp "$SCREEN_MAP_SEED/library.althbackup" "$SCREEN_MAP_SEED/cities.json" "$demo/"

  seed_model "$data/Library/Application Support/RecommendationModels/v4"
  rm -f "$data/Library/Application Support/RecommendationModels/v4/picked-rails.json"
  rm -f "$data/Library/Caches/picked-for-you.json"
}

seed_model() {
  local installed=$1
  local newest=("$models"/[0-9]*(N/[-1]))

  if [[ -z $newest ]]; then
    print -u2 "no v4 model in $models - run fetch-model.sh; recommendation flows will fail"
    return 0
  fi

  rm -rf "$installed/packages" "$installed"/*.mlmodelc(N)
  mkdir -p "$installed/packages"
  rsync -a "$newest" "$installed/packages/"

  if [[ -d $models/compiled ]]; then
    rsync -a "$models/compiled"/*.mlmodelc "$installed/"
    rsync -a "$models/compiled/search" "$installed/packages/${newest:t}/"
  fi
}

seed_files_app() {
  local home=$(xcrun simctl getenv "$id" HOME)
  local group storage owner

  # "On My iPhone" in the files picker is this app group, found only by its metadata identifier
  for group in "$home"/Containers/Shared/AppGroup/*(N/); do
    owner=$(plutil -extract MCMMetadataIdentifier raw "$group/.com.apple.mobile_container_manager.metadata.plist" 2>/dev/null || true)
    [[ $owner == group.com.apple.FileProvider.LocalStorage ]] || continue

    storage="$group/File Provider Storage"
    rm -rf "$storage"
    mkdir -p "$storage"
    cp "$SCREEN_MAP_SEED/library.althbackup" "$storage/demo-library.althbackup"
    python3 "$repo/Scripts/ScreenMap/drift_backups.py" "$SCREEN_MAP_SEED/library.althbackup" "$storage"
  done
}

flow_classes() {
  local pattern
  case $target in
    */*) print ${target%%/*}; return ;;
    all) pattern='ScreenMap\w+' ;;
    staged) pattern='ScreenMap\w+Staged' ;;
    ScreenMap*) pattern="$target\w*" ;;
    *) pattern="ScreenMap${(C)target}\w*" ;;
  esac

  grep -rhoE "class $pattern: ScreenMapCase" "$repo/Demos/ScreenMap" | awk '{print $2}' | tr -d ':'
}

set_photo_access() {
  local class
  for class in "$@"; do
    case $class in
      ScreenMapStatePhotosSaved*) xcrun simctl privacy "$id" grant photos $app ;;
      ScreenMapPhotos*) xcrun simctl privacy "$id" reset photos $app ;;
    esac
  done
}

start_recording() {
  [[ -n ${SCREEN_MAP_CLIP:-} ]] || return 0
  local log=$SCREEN_MAP_CLIP/recorder.log

  mkdir -p "$SCREEN_MAP_CLIP"
  rm -f "$SCREEN_MAP_CLIP"/{take.mp4,rolling,recorder.log}
  pkill -INT -f "simctl io $id recordVideo" || true
  while pgrep -f "simctl io $id recordVideo" >/dev/null; do :; done

  xcrun simctl io "$id" recordVideo --codec h264 --force "$SCREEN_MAP_CLIP/take.mp4" 2> "$log" &
  recorder=$!

  # clip offsets count from the real start of the video, which the recorder only logs once it begins
  while kill -0 $recorder 2>/dev/null && ! grep -q "Recording started" "$log"; do :; done
  if ! grep -q "Recording started" "$log"; then
    recorder=
    die "recorder did not start: $(<$log)"
  fi

  zmodload zsh/datetime
  print "$EPOCHREALTIME" > "$SCREEN_MAP_CLIP/rolling"
}

run_flows() {
  local classes=($@) only=() quiet=(-quiet) class
  for class in $classes; do only+=(-only-testing:"$scheme/$class"); done
  [[ $target != */* ]] || only=(-only-testing:"$scheme/$target")
  [[ -z ${SCREEN_MAP_CLIP:-} ]] || quiet=()

  local bundle="$results/${target//\//-}-$simulator-$(date +%Y%m%d-%H%M%S).xcresult"
  mkdir -p "$shots" "$results"
  print "results in $bundle"

  # xcodebuild hands TEST_RUNNER_* to the test process with the prefix stripped
  TEST_RUNNER_SCREEN_MAP_OUT="$shots" TEST_RUNNER_SCREEN_MAP_NODES="$nodes" \
    TEST_RUNNER_SCREEN_MAP_DEMO="${SCREEN_MAP_DEMO:-replay}" \
    xcodebuild test-without-building \
      -project "$repo/Aletheia.xcodeproj" -scheme $scheme \
      -destination "id=$id" -derivedDataPath "$derived" \
      -resultBundlePath "$bundle" -parallel-testing-enabled NO $only $quiet |
    tee ${SCREEN_MAP_CLIP:+"$SCREEN_MAP_CLIP/steps.log"}
}

stamp_shots() {
  [[ -z ${SCREEN_MAP_NO_STAMP:-} ]] || return 0
  SCREEN_MAP_NODES="$nodes" python3 "$repo/Scripts/ScreenMap/stamp.py" "$shots" --since "$marker"
}

main() {
  check_settings
  prepare_simulator
  build
  [[ $target != build ]] || return 0

  install_apps
  install_extra_sources
  seed_app_data
  seed_files_app

  local classes=($(flow_classes))
  (( $#classes )) || die "no flow classes for $target"

  xcrun simctl terminate "$id" $app 2>/dev/null || true
  set_photo_access $classes

  marker=$(mktemp)
  trap 'stop_recording "$recorder"; rm -f "$marker"' EXIT
  trap 'exit 130' INT TERM

  start_recording
  local code=0
  run_flows $classes || code=$?
  stop_recording "$recorder"
  recorder=

  stamp_shots
  print "shots in $shots"
  return $code
}

main
