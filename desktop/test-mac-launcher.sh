#!/bin/bash
# Regression test with a release-style engine stub. Run from desktop.
set -euo pipefail
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
export HOME="$sandbox/Mac user"
game="$HOME/Applications/New Haven.app"
cache="$HOME/Library/Application Support/New Haven Updates/valley-v2"
folder="$HOME/Desktop/New-Haven-Play"
mkdir -p "$game/Contents/MacOS" "$game/Contents/Resources" "$folder" "$HOME/Downloads" "$sandbox/bin"
cp ../releases/valley.pck "$folder/"
cp ../releases/valley.pck "$sandbox/download"
export simulated_server="$sandbox/download"
# Isolate app discovery from real machine installs and inject stand-ins for Apple tools.
sed -e 's|^export PATH=|export PATH="$sandbox/bin":|' -e 's|in "/Applications/New Haven.app" |in |' Play-New-Haven.command >"$HOME/Downloads/Play-New-Haven.command"
export sandbox
cat >"$game/Contents/MacOS/New Haven" <<'STUB'
#!/bin/bash
set -eu
[ "$#" = 0 ] || exit 90
[ "$PWD" = "$HOME/Library/Application Support/New Haven Updates/valley-v2/Playable/New Haven.app/Contents/MacOS" ] || exit 91
[ -x ./haven ] || exit 92
cp "../Resources/New Haven.pck" "$HOME/seen"
STUB
echo "previous" > "$game/Contents/Resources/New Haven.pck"
touch "$game/Contents/MacOS/haven"
cat > "$sandbox/bin/ditto" <<'STUB'
#!/bin/bash
echo copy >> "$HOME/copies"
cp -R "$1" "$2"
STUB
cat > "$sandbox/bin/osascript" <<'STUB'
#!/bin/bash
if [[ "$*" == *"Check for updates"* ]]; then echo "$choice_test"
elif [[ "$*" == *"Install and play"* && "$permission" = no ]]; then exit 1
fi
STUB
cat > "$sandbox/bin/codesign" <<'STUB'
#!/bin/bash
[[ "${!#}" == "$HOME/Library/Application Support/New Haven Updates/"* ]] || exit 93
if [ "$1" = "--force" ]; then [ "$signing" = ok ] || exit 94; fi
STUB
cat > "$sandbox/bin/curl" <<'STUB'
#!/bin/bash
echo network >> "$HOME/network"
if [ "$scenario" = offline ]; then exit 1; fi
if [[ "$*" == *"valley.sha256"* ]]; then
  shasum -a256 "$simulated_server" | awk '{print $1}' > "${!#}"
elif [ "$scenario" = bad ]; then
  printf GDPCbad > "${!#}"
else
  cp "$simulated_server" "${!#}"
fi
STUB
chmod +x "$sandbox/bin/"* "$game/Contents/MacOS/"*
export signing=ok choice_test=Play permission=yes scenario=offline
run_launcher() { bash "$HOME/Downloads/Play-New-Haven.command"; }
run_launcher
cmp "$HOME/seen" "$folder/valley.pck"
test ! -e "$HOME/network"
run_launcher
test "$(wc -l < "$HOME/copies" | tr -d ' ')" = 1
export choice_test="Check for updates"
run_launcher
export scenario=valid
run_launcher
test ! -e "$cache/current.pck"
printf update >> "$simulated_server"
export scenario=bad
run_launcher
test ! -e "$cache/current.pck"
export scenario=valid permission=no
run_launcher
test ! -e "$cache/current.pck"
export permission=yes signing=fail
if run_launcher; then exit 95; fi
test ! -e "$cache/current.pck"
cmp "$folder/valley.pck" "$cache/Playable/New Haven.app/Contents/Resources/New Haven.pck"
export signing=ok
run_launcher
cmp "$HOME/seen" "$simulated_server"
cmp "$cache/current.pck" "$simulated_server"
cmp "$cache/previous.pck" "$folder/valley.pck"
export choice_test=Play
run_launcher
cmp "$HOME/seen" "$simulated_server"
test "$(cat "$game/Contents/Resources/New Haven.pck")" = previous
echo "Passed offline startup, reuse, update checks, failed signing, rollback protection and zero-argument launch."
