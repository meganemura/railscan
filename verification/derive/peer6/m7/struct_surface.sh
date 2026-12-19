#!/usr/bin/env bash
set -eu
d=verification/derive/peer6/m7
lib=tmp/r91/structlib
mkdir -p "$lib"
export LEAN_PATH=$PWD/$lib
for mod in StructRead StructState; do
  sed '/^def main/,$d' "$d/$mod.lean" >"$lib/$mod.lean"
  (cd "$lib"; lean -o "$mod.olean" "$mod.lean")
done
lean "$d/StructSurface.lean"
ruby "$d/struct_surface.rb" "$@"
ruby "$d/struct_bind_probe.rb" "$2/surface.json"
