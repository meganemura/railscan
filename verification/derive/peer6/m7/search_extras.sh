#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/search_extras.rb" "$o"
lean --run "$d/SearchExtras.lean" "$o"
ruby "$d/search_extras.rb" "$o" check
rbs -I "$o/search_extended.rbs" validate
