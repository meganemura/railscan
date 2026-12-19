#!/usr/bin/env bash
set -eu
d=verification/derive/peer6/m7
lib=tmp/r91/tablelib
mkdir -p "$lib"
export LEAN_PATH=$PWD/$lib:$PWD/tmp/r91/rev4
lean -o "$lib/NestedFrame.olean" "$d/NestedFrame.lean"
for module in ViewKeys TableLiteral; do
  sed '/^def main/,$d' "$d/$module.lean" >"$lib/$module.lean"
  (cd "$lib"; lean -o "$module.olean" "$module.lean")
done
lean "$d/TableRoute.lean"
ruby "$d/table_route.rb" tmp/r91/vk1 tmp/r91/table1 "$1"
