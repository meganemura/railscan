#!/bin/bash
set -eu
root=$(realpath "$1")
out=$(realpath -m "$2")
cd "$(dirname "$0")"
mkdir -p "$out"
export LEAN_PATH=$(mktemp -d "$out/lean.XXXXXX")
ruby inventory.rb "$root" "$out/before" > "$out/before.log"
lean -o "$LEAN_PATH/SourceExits.olean" SourceExits.lean
lean -o "$LEAN_PATH/Body.olean" Body.lean
ruby compare.rb
ruby lower.rb "$root" "$out/current" > "$out/current.log"
ruby audit.rb "$root" "$out/current" > "$out/audit.log"
tail -1 "$out/audit.log"
ruby symbolic.rb "$out/current/rows.json"
