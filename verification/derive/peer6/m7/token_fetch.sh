#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
lean "$d/HashFetch.lean"
ruby "$d/hash_fetch.rb"
ruby "$d/token_fetch.rb" "$o"
lean --run "$d/TokenFetch.lean" "$o"
ruby "$d/token_fetch.rb" "$o" read
cat "$o/search_extended.rbs" "$o/token_readers.rbs" >"$o/token_diagnostic.rbs"
rbs -I "$o/token_diagnostic.rbs" validate
