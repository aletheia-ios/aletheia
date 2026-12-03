#!/bin/zsh
# shared helpers for the zsh scripts in Scripts/, sourced rather than run
# loads machine settings from .local/scripts.env, see Scripts/scripts.env.example

repo=${${(%):-%x}:A:h:h}
script=$ZSH_ARGZERO

load_settings() {
  local settings=$repo/.local/scripts.env name value
  [[ -f $settings ]] || return 0

  # a value already in the environment wins, site-clips.sh relies on it to steer capture.sh
  while IFS='=' read -r name value; do
    [[ $name == [A-Z_]* ]] || continue
    [[ -n ${(P)name:-} ]] || export "$name=${(e)${(Q)value}}"
  done < $settings
}

die() {
  print -u2 -- "$*"
  exit 1
}

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$script" >&2
  exit 1
}

need() {
  local setting=$1 meaning=$2
  [[ -n ${(P)setting:-} ]] || die "set $setting in .local/scripts.env: $meaning"
}

simulator_id() {
  xcrun simctl list devices -j |
    jq -r --arg name "$1" 'first(.devices[][] | select(.name == $name) | .udid) // empty'
}

delete_simulator() {
  local id=$(simulator_id "$1")
  [[ -n $id ]] || return 0
  xcrun simctl shutdown "$id" 2>/dev/null || true
  xcrun simctl delete "$id"
}

clone_simulator() {
  local source_name=$1 clone_name=$2
  local source_id=$(simulator_id "$source_name")
  [[ -n $source_id ]] || die "no simulator named $source_name to clone"

  xcrun simctl shutdown "$source_id" 2>/dev/null || true
  xcrun simctl clone "$source_id" "$clone_name"
}

dress_simulator() {
  local id=$1
  xcrun simctl ui "$id" appearance dark
  xcrun simctl status_bar "$id" override \
    --time "9:41" --batteryState charged --batteryLevel 100 \
    --cellularMode active --cellularBars 4 --wifiMode active --wifiBars 3 \
    --dataNetwork wifi
}

stop_recording() {
  local recorder=$1
  [[ -n $recorder ]] || return 0
  # recordVideo only finalises the mp4 on SIGINT
  kill -INT $recorder 2>/dev/null || true
  wait $recorder 2>/dev/null || true
}

load_settings
