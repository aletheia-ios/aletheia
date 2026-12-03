#!/bin/zsh
# records a SiteClips flow and cuts it into the website's mp4 and poster jpg
# usage: Scripts/ScreenMap/site-clips.sh <SiteClipClass/test> <name>
#        Scripts/ScreenMap/site-clips.sh <name> --cut   re-cuts the last take
# settings: SITE_CLIPS_SOURCE_SIM, or SCREEN_MAP_SOURCE_SIM, see Scripts/scripts.env.example
# SITE_CLIPS_OUT sets the output folder, SITE_CLIPS_NO_BUILD=1 skips the build
set -euo pipefail
source "${0:A:h:h}/lib.sh"

out=${SITE_CLIPS_OUT:-$repo/.local/site-clips/out}
takes=$repo/.local/site-clips
max_bytes=5000000

record_take() {
  local flow=$1 name=$2
  SCREEN_MAP_SOURCE_SIM=${SITE_CLIPS_SOURCE_SIM:-${SCREEN_MAP_SOURCE_SIM:-}} \
    SCREEN_MAP_SIM=${SITE_CLIPS_SIM:-aletheia-site-clips} \
    SCREEN_MAP_CLIP="$takes/$name" SCREEN_MAP_NO_STAMP=1 SCREEN_MAP_NO_BUILD=${SITE_CLIPS_NO_BUILD:-} \
    "$repo/Scripts/ScreenMap/capture.sh" "$flow"
}

clip_start() {
  local take=$1 name=$2
  python3 "$repo/Scripts/Demo/demo-clips.py" "$take/steps.log" "$(<$take/rolling)" |
    awk -v name="$name" '$1 == name { print $2 }'
}

# the last scene cut is the app tearing down, so the clip ends just before it
teardown_time() {
  local video=$1
  ffmpeg -nostdin -i "$video" -vf "select='gt(scene,0.3)',showinfo" -f null - 2>&1 |
    grep -oE 'pts_time:[0-9.]+' | tail -1 | cut -d: -f2
}

encode() {
  local video=$1 start=$2 length=$3 name=$4
  local filters="fps=30,trim=start=$start:duration=$length,setpts=PTS-STARTPTS,scale=720:1564:flags=lanczos"

  ffmpeg -nostdin -y -loglevel error -i "$video" -an -vf "$filters" \
    -c:v libx264 -preset slow -crf 24 -pix_fmt yuv420p -movflags +faststart "$out/$name.mp4"
  ffmpeg -nostdin -y -loglevel error -i "$out/$name.mp4" -frames:v 1 -q:v 3 "$out/$name.jpg"
}

main() {
  local name
  if [[ ${2:-} == --cut ]]; then
    name=$1
  else
    [[ -n ${2:-} ]] || usage
    name=$2
    record_take "$1" "$name"
  fi

  local take=$takes/$name
  [[ -f $take/rolling ]] || die "no take for $name"

  local start=$(clip_start "$take" "$name")
  [[ -n $start ]] || die "no DEMO-CLIP $name start/end in $take/steps.log"

  local ending=$(teardown_time "$take/take.mp4")
  [[ -n $ending ]] || die "no teardown cut in $take/take.mp4"

  local length=$(awk -v end="$ending" -v start="$start" 'BEGIN { printf "%.2f", end - 0.1 - start }')
  (( length > 0 )) || die "teardown cut at ${ending}s comes before the step start at ${start}s"

  mkdir -p "$out"
  encode "$take/take.mp4" "$start" "$length" "$name"

  local size=$(stat -f %z "$out/$name.mp4")
  print "$out/$name.mp4  ${length}s  $(( size / 1024 )) KB"
  (( size < max_bytes )) || die "over 5 MB: raise -crf in $script"
}

main "$@"
