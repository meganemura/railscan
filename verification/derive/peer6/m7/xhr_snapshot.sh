#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/xhr_snapshot.rb" "$o"
lean --run "$d/AliasSnapshot.lean" "$o"
ruby "$d/xhr_read.rb" "$o"
sha256sum "$o"/xhr{.json,0.tsv}
