#!/usr/bin/env bash
set -eu
d=verification/derive/peer6/m7
lib=tmp/r91/macroproof
mkdir -p "$lib"
for n in enum delegated_type; do
  if [ ! -f "$lib/$n.rb" ]; then
    curl -fsSL "https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/activerecord/lib/active_record/$n.rb" -o "$lib/$n.rb"
  fi
done
sed '/^def main/,$d' "$d/ScopedForward.lean" >"$lib/ScopedForward.lean"
(cd "$lib"; lean -o ScopedForward.olean ScopedForward.lean)
export LEAN_PATH=$PWD/$lib
lean "$d/MacroReturn.lean"
ruby "$d/macro_return.rb" "$@" "$lib"
