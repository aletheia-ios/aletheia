#!/bin/zsh
set -euo pipefail

repo=${0:A:h:h}
out=${SITE_CLIPS_OUT:-$HOME/Repositories/aletheia/.local/site-clips}
take="$repo/.local/site-clips"

if [[ "${2:-}" == --cut ]]; then
  name=$1
else
  [[ -n "${2:-}" ]] || { sed -n '2,6p' "$0"; exit 1 }
  name=$2
  SCREEN_MAP_SOURCE_SIM=${SITE_CLIPS_GOLDEN:-Golden} SCREEN_MAP_SIM=${SITE_CLIPS_SIM:-aletheia-site-clips} SCREEN_MAP_CLIP="$take/$name" SCREEN_MAP_NO_STAMP=1 \
    SCREEN_MAP_NO_BUILD=${SITE_CLIPS_NO_BUILD:-} "$repo/scripts/screen-map/capture.sh" "$1"
fi

[[ -f "$take/$name/rolling" ]] || { print -u2 "no take for $name"; exit 1 }
mkdir -p "$out"

cut=($(python3 "$repo/scripts/demo-clips.py" "$take/$name/steps.log" "$(<"$take/$name/rolling")" | awk -v n="$name" '$1 == n'))
(( $#cut )) || { print -u2 "no DEMO-CLIP $name start/end in $take/$name/steps.log"; exit 1 }

ending=$(ffmpeg -nostdin -i "$take/$name/take.mp4" -vf "select='gt(scene,0.3)',showinfo" -f null - 2>&1 |
  grep -oE 'pts_time:[0-9.]+' | tail -1 | cut -d: -f2)
[[ -n "$ending" ]] || { print -u2 "no teardown cut in $take/$name/take.mp4"; exit 1 }
cut[3]=$(awk -v e="$ending" -v s="$cut[2]" 'BEGIN { printf "%.2f", e - 0.1 - s }')
(( cut[3] > 0 )) || { print -u2 "teardown cut at ${ending}s comes before the step start at ${cut[2]}s"; exit 1 }

ffmpeg -nostdin -y -loglevel error -i "$take/$name/take.mp4" -an \
  -vf "fps=30,trim=start=$cut[2]:duration=$cut[3],setpts=PTS-STARTPTS,scale=720:1564:flags=lanczos" -c:v libx264 -preset slow -crf 24 -pix_fmt yuv420p \
  -movflags +faststart "$out/$name.mp4"
ffmpeg -nostdin -y -loglevel error -i "$out/$name.mp4" -frames:v 1 -q:v 3 "$out/$name.jpg"

size=$(stat -f %z "$out/$name.mp4")
print "$out/$name.mp4  ${cut[3]}s  $(( size / 1024 )) KB"
(( size < 5000000 )) || { print -u2 "over 5 MB: raise -crf in $0"; exit 1 }
