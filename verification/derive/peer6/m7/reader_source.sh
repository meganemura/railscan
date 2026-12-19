#!/usr/bin/env bash
# No historical slots, candidate declarations, generated app RBS or prior outputs.
set -euo pipefail
d=$(dirname "$0")
o=$1
app=verification/targets/lobsters
export LEAN_PATH="$PWD/$o"
ruby "$d/bypass_sites.rb" "$o" "$app"
ruby "$d/lb_readers.rb" "$app" "$o/lobsters.json" - "$o"
for part in lb_setters reader_paths reader_calls reader_flow reader_parser reader_roots; do
  ruby "$d/$part.rb" "$app" "$o"
done
test ! -e "$o/slots.json"
cp "$d/ReaderBypass.lean" "$o"
sed 's/^def main /def phaseMain /' "$d/ReaderPhase.lean" >"$o/ReaderPhase.lean"
sed '/^def main /,/^  IO.FS.writeFile/d' "$d/LbReaders.lean" >"$o/LbReaders.lean"
sed '/^def main /,$d' "$d/PathSemantics.lean" >"$o/PathSemantics.lean"
(cd "$o"; for n in ReaderPhase ReaderBypass LbReaders PathSemantics; do lean -o "$n.olean" "$n.lean"; done)
lean --run "$d/ReaderRoots.lean" "$o"
lean --run "$d/ValueCoverage.lean" "$o"
bash "$d/reader_output.sh" "$o"
sha256sum "$o/roots20.rbs" "$o/decoded20.json"
