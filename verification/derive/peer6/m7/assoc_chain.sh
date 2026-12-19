#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
lean --run "$d/AssocChain.lean" "$o"
ruby "$d/assoc_chain.rb" "$o"
ruby "$d/assoc_chain_probe.rb" "$o"
rbs -I "$o/assoc_chain0.rbs" validate
sha256sum "$o"/{assoc_chain_sources.json,assoc_chain0.rbs}
ruby "$d/assoc_ripper.rb" "$o"
sed '/^def main /,$d' "$d/AssocChain.lean" >"$o/AssocChain.lean"
(cd "$o"; lean -o AssocChain.olean AssocChain.lean)
LEAN_PATH="$o" lean --run "$d/AssocLower.lean" "$o"
ruby -rjson -e 'raise unless JSON.load_file(ARGV[0]).first.last == JSON.load_file(ARGV[1])' "$o/assoc_chain.json" "$o/assoc_recomputed.json"
sha256sum "$o"/{assoc_raw.json,assoc_recomputed.json}
sed '/^def main /,$d' "$d/AssocLower.lean" >"$o/AssocLower.lean"
(cd "$o"; LEAN_PATH=. lean -o AssocLower.olean AssocLower.lean)
LEAN_PATH="$o" lean --run "$d/AssocBytes.lean" "$o"
sed '/^def main /,$d' "$d/AssocBytes.lean" >"$o/AssocBytes.lean"
(cd "$o"; LEAN_PATH=. lean -o AssocBytes.olean AssocBytes.lean)
ruby "$d/assoc_witness.rb" "$o"
LEAN_PATH="$o" lean "$o/AssocWitness.lean"
sha256sum "$o/AssocWitness.lean"
cmp "$o/AssocWitness.lean" "$d/AssocWitness.lean"
ruby "$d/assoc_provenance.rb" "$o"
LEAN_PATH="$o" lean --run "$d/AssocOrigin.lean" "$o"
sha256sum "$o/assoc_manifest.json"
