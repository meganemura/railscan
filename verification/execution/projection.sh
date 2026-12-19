#!/bin/bash
set -eu
# Reuse the checked imports of clean.sh.
export LEAN_PATH=$(realpath "$1")
peer=$(realpath "$2")
root=$(realpath "$3")
rows=$(realpath "$4")
input=$(realpath "$5")
sha=$6
out=$(realpath -m "$7")
cd "$(dirname "$0")"
echo "a328da08f4b6672e459f22ce81f04e15b47496e7feca45e04fd83c805bf21baa  $peer" | sha256sum -c -
sed '/^def main/,$d' "$peer" > "$LEAN_PATH/PeerWrites.lean"
(cd "$LEAN_PATH"; lean -o PeerWrites.olean PeerWrites.lean)
ruby audit.rb "$root" "$rows" > "$LEAN_PATH/validation.log"
ruby project_slots.rb "$rows/rows.json" "$input" "$sha" "$out"
lean --run Projection.lean "$out/writes.json" > "$out/writes.log"
lean --run CheckedSend.lean "$out/term.json" > "$out/terminal.log"
ruby -rjson -e '
  a,b=ARGV.map { |f| JSON.parse(File.readlines(f).last) }
  raise unless (a & b).empty? && (a+b).uniq.size == a.size+b.size
  p [a,b,(a+b).size]
' "$out/writes.log" "$out/terminal.log"
