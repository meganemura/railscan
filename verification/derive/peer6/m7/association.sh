#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/association.rb" "$o"
lean --run "$d/Association.lean" "$o"
ruby "$d/association_read.rb" "$o"
rbs -I "$o/related.rbs" validate
sha256sum "$o"/{assoc.json,assoc_skipped.json,related.rbs}
sed '/^def main /,$d' "$d/Association.lean" >"$o/Association.lean"
(cd "$o"; lean -o Association.olean Association.lean)
LEAN_PATH="$o" lean --run "$d/AssocCheck.lean" "$o"
