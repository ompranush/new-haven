#!/bin/bash
# New Haven for macOS. Compatible with the Valley release template.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077
cd "$(dirname "$0")"
root="$PWD"
cache="$HOME/Library/Application Support/New Haven Updates/valley-v2"
url="https://raw.githubusercontent.com/ompranush/new-haven/refs/heads/desktop/living-valley/releases"
work=""
cleanup() {
  if [ -n "$work" ]; then rm -rf "$work"; fi
}
trap cleanup EXIT
fail() {
  printf 'New Haven: %s\n' "$1" >&2
  osascript -e "display alert \"New Haven\" message \"$1\" as warning" >/dev/null || true
  exit 1
}
hash_file() {
  shasum -a 256 "$1" | awk '{print $1}'
}
fetch_pack() {
  curl -q --fail --silent --show-error --max-time 18 --max-filesize 8000000 --proto '=https' "$url/$1" -o "$2"
}
check_pack() {
  [ -s "$1" ] && [ "$(head -c 4 "$1")" = "GDPC" ] && [ "$(hash_file "$1")" = "$2" ]
}

source_app=""
for app in "/Applications/New Haven.app" "$HOME/Applications/New Haven.app" "$root/New Haven.app"; do
  if [ -x "$app/Contents/MacOS/New Haven" ] && [ -x "$app/Contents/MacOS/haven" ] && [ -s "$app/Contents/Resources/New Haven.pck" ]; then
    source_app="$app"
    break
  fi
done
[ -n "$source_app" ] || fail "Keep the original Valley version of New Haven.app in Applications."
mkdir -p "$cache"
work=$(mktemp -d "$cache/stage.XXXXXXXX")
pack="$root/valley.pck"
if [ ! -s "$pack" ]; then pack="$HOME/Desktop/New-Haven-Play/valley.pck"; fi
initial=2d9da71cfda045eda729d8f889fcaaa89541337b73cab353abb804fdbb42cfc4
if [ -s "$cache/current.pck" ]; then
  pack="$cache/current.pck"
elif ! check_pack "$pack" "$initial"; then
  fail "Place this launcher beside the original valley.pck from New-Haven-Play.zip."
fi
digest=$(hash_file "$pack")
check_pack "$pack" "$digest" || fail "Cached pack damaged. Move current.pck out of the New Haven Updates/valley-v2 folder and retry."

choice=$(osascript -e 'button returned of (display dialog "Quit any other copy of New Haven first. Play uses the local files. Check for updates contacts ompranush/new-haven on GitHub." with title "New Haven" buttons {"Cancel", "Check for updates", "Play"} default button "Play" cancel button "Cancel")') || exit 0
pending=""
if [ "$choice" = "Check for updates" ]; then
  msg="Could not verify an update. Your existing version is unchanged."
  if fetch_pack valley.sha256 "$work/hash"; then
    wanted=$(cat "$work/hash")
    if [ "$wanted" = "$digest" ]; then
      msg="You already have the latest game pack."
    elif [[ "$wanted" =~ ^[a-f0-9]{64}$ ]] && fetch_pack valley.pck "$work/new.pck" && check_pack "$work/new.pck" "$wanted"; then
      osascript -e 'display dialog "Install and play the new game pack from the living-valley branch? It contains executable game scripts. Your original app stays in place." with title "New Haven" buttons {"Cancel", "Install"} default button "Install" cancel button "Cancel"' >/dev/null || exit 0
      pending="$work/new.pck"
    fi
  fi
  if [ -z "$pending" ]; then
    osascript -e "display dialog \"$msg\" with title \"New Haven\" buttons {\"Cancel\", \"Play\"} default button \"Play\" cancel button \"Cancel\"" >/dev/null || exit 0
  fi
fi

# The release engine reads the resource inside the bundle. Stage in a
# private directory and sign from the nested helper outwards.
prepare_copy() {
  local data="$1" expected="$2" staged="$work/New Haven.app"
  local resource="$staged/Contents/Resources/New Haven.pck"
  local current="$cache/Playable/New Haven.app"
  if check_pack "$current/Contents/Resources/New Haven.pck" "$expected" && codesign --verify --deep --strict "$current"; then
    return 0
  fi
  echo "Preparing the playable copy of New Haven…"
  ditto "$source_app" "$staged" || return 1
  [ ! -L "$staged/Contents" ] && [ ! -L "$staged/Contents/Resources" ] && [ ! -L "$resource" ] || return 1
  cp "$data" "$resource" || return 1
  check_pack "$resource" "$expected" || return 1
  codesign --force --sign - "$staged/Contents/MacOS/haven" || return 1
  codesign --force --sign - "$staged" || return 1
  codesign --verify --deep --strict "$staged" || return 1
  mkdir -p "$cache/Playable" || return 1
  if [ -e "$current" ]; then mv "$current" "$work/old.app" || return 1; fi
  if ! mv "$staged" "$current"; then
    if [ -d "$work/old.app" ]; then mv "$work/old.app" "$current"; fi
    return 1
  fi
}

if [ -n "$pending" ]; then
  prepare_copy "$pending" "$wanted" || fail "Update preparation failed. The installed game and previous pack are unchanged. See Terminal for details."
  cp "$pack" "$work/previous.pck"
  mv -f "$work/previous.pck" "$cache/previous.pck"
  mv -f "$pending" "$cache/current.pck"
else
  prepare_copy "$pack" "$digest" || fail "Could not prepare the playable copy. Your installed app is unchanged. See Terminal for details."
fi
cleanup
trap - EXIT
cd "$cache/Playable/New Haven.app/Contents/MacOS"
exec "./New Haven"
