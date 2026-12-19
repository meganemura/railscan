#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
sed '/^def main /,$d' "$d/PathSemantics.lean" >"$o/PathSemantics.lean"
(cd "$o"; lean -o PathSemantics.olean PathSemantics.lean)
lean --run "$d/ValueCoverage.lean" "$o"
ruby -r"./$d/lb_setter_read.rb" -e '
dir=ARGV.first
p (0..20).map{|i|
  got=JSON.load_file("#{dir}/values#{i}.json")
  expected=members("#{dir}/roots#{i}.rbs").keys.map{|pair|pair.join("#")}
  raise i.to_s unless got.sort==expected.sort
  got.size
}.tally' "$o"
