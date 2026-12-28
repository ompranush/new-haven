#!/bin/bash
# Run on Apple Silicon with Rust, Godot 4.8 and matching export templates.
set -euo pipefail
cd "$(dirname "$0")"
export PATH="/Applications/Godot.app/Contents/MacOS:$PATH"
engine="${GODOT:-Godot}"
cargo build --locked --release
mkdir -p dist
touch target/.gdignore dist/.gdignore
"$engine" --headless --import
"$engine" --headless --export-release Mac "$PWD/dist/New Haven.zip"
ditto -xk "dist/New Haven.zip" dist
app="dist/New Haven.app"
cp target/release/haven "$app/Contents/MacOS/haven"
codesign --force --sign - "$app/Contents/MacOS/haven"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" "dist/New-Haven-M1.zip"
