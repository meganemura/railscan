#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
mkdir -p "$o"
cp "$d/LastWriteMap.lean" "$o/"
(cd "$o"; lean -o LastWriteMap.olean LastWriteMap.lean)
ruby "$d/helper_readback.rb" "$o"
LEAN_PATH="$o" lean --run "$d/HelperReadback.lean" "$o"
ruby -rrbs -e '
9.times do |i|
  raw = File.read("#{ARGV.fetch(0)}/readback#{i}.rbs")
  rows = RBS::Parser.parse_signature(raw).last.flat_map do |c|
    c.members.map { |m| [c.name.to_s,m.name,m.kind,m.overloads.map { |o| o.method_type.to_s }] }
  end
  expected = [["::ReadbackProbe",:explain,:instance,["[T] (T) -> T"]],
              ["::ReadbackProbe",:explain_text,:instance,["() -> ::String"]]]
  raise unless rows == (i < 2 ? expected : i == 8 ? expected.last(1) : [])
end' "$o"
rbs -I "$o/readback0.rbs" validate
sha256sum "$o"/{readback.json,readback0.rbs}
sed '/^def main /,$d' "$d/HelperReadback.lean" >"$o/HelperReadback.lean"
(cd "$o"; LEAN_PATH=. lean -o HelperReadback.olean HelperReadback.lean)
LEAN_PATH="$o" lean "$d/ReadbackJoin.lean"
