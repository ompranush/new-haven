#!/bin/bash
# Use the installed engine and adjacent Rust helper. Never write into the app.
set -eu
cd "$(dirname "$0")"
root="$PWD"
exe=""
for app in "/Applications/New Haven.app" "$HOME/Applications/New Haven.app" "$root/New Haven.app"; do
  if [ -x "$app/Contents/MacOS/New Haven" ] && [ -x "$app/Contents/MacOS/haven" ]; then
    exe="$app/Contents/MacOS/New Haven"
    break
  fi
done
if [ -z "$exe" ] || [ ! -s "$root/valley.pck" ]; then
  echo "Keep valley.pck beside this launcher and New Haven.app in Applications."
  exit 1
fi
cache="$HOME/Library/Application Support/New Haven Updates/valley-v2"
mkdir -p "$cache"
url="https://raw.githubusercontent.com/ompranush/new-haven/refs/heads/desktop/living-valley/releases"
hash_file() {
  shasum -a 256 "$1" | awk '{print $1}'
}
fetch_pack() {
  curl -q --fail --silent --show-error --max-time 18 --max-filesize 8000000 --proto '=https' "$url/$1" -o "$2"
}
pack="$root/valley.pck"
if [ -s "$cache/current.pck" ]; then pack="$cache/current.pck"; fi
choice=$(osascript -e 'button returned of (display dialog "Quit any running copy of New Haven first. Play offline, or check ompranush/new-haven on GitHub for a game update." with title "New Haven" buttons {"Cancel", "Check for updates", "Play"} default button "Play" cancel button "Cancel")') || exit 0
if [ "$choice" = "Check for updates" ]; then
  tmp=$(mktemp -d "$cache/update.XXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  msg="Could not verify an update. Your existing version is unchanged."
  if fetch_pack valley.sha256 "$tmp/hash"; then
    wanted=$(cat "$tmp/hash")
    if [ "$wanted" = "$(hash_file "$pack")" ]; then
      msg="You already have the latest game pack."
    elif [[ "$wanted" =~ ^[a-f0-9]{64}$ ]] && fetch_pack valley.pck "$tmp/new.pck" && [ "$(head -c 4 "$tmp/new.pck")" = "GDPC" ] && [ "$(hash_file "$tmp/new.pck")" = "$wanted" ]; then
      osascript -e 'display dialog "Install the new game pack from the living-valley branch? It contains executable game scripts. Your original app stays in place." with title "New Haven" buttons {"Cancel", "Install"} default button "Install" cancel button "Cancel"' >/dev/null || exit 0
      cp "$pack" "$tmp/previous.pck"
      mv -f "$tmp/previous.pck" "$cache/previous.pck"
      mv -f "$tmp/new.pck" "$cache/current.pck"
      pack="$cache/current.pck"
      msg="Update installed."
    fi
  fi
  osascript -e "display dialog \"$msg\" with title \"New Haven\" buttons {\"Cancel\", \"Play\"} default button \"Play\" cancel button \"Cancel\"" >/dev/null || exit 0
  rm -rf "$tmp"
  trap - EXIT
fi
exec "$exe" --main-pack "$pack"
