#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
bash "$d/reader_page.sh" "$o"
cp "$d/RelationPath.lean" "$o"
(cd "$o"; lean -o RelationPath.olean RelationPath.lean)
ruby "$d/search_exit.rb" "$o"
lean --run "$d/SearchExit.lean" "$o"
ruby "$d/search_exit.rb" "$o" read
sed 's/^def main /def exitMain /' "$d/SearchExit.lean" >"$o/SearchExit.lean"
(cd "$o"; lean -o SearchExit.olean SearchExit.lean)
ruby "$d/search_yield.rb" "$o"
lean "$d/SearchYield.lean"
