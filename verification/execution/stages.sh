#!/bin/bash
set -eu
app=$(realpath "$1")
dir=$(realpath "$2")
input=$(realpath "$3")
sha=$4
out=$(realpath -m "$5")
cd "$(dirname "$0")"
export LEAN_PATH=$(mktemp -d)
for f in SourceExits Body; do lean -o "$LEAN_PATH/$f.olean" "$f.lean"; done
ruby audit.rb "$app" "$dir" > "$LEAN_PATH/audit.log"
ruby dispatch_test.rb
ruby slots_test.rb
ruby table_test.rb
lean -o "$LEAN_PATH/Witness.olean" Witness.lean
ruby witnesses.rb "$dir/rows.json" "$out/proofs"
lean "$out/proofs/Examples.lean"
ruby slots.rb "$dir" "$input" "$sha" "$out"
ruby summarize.rb "$out"
