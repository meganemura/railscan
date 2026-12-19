#!/usr/bin/env bash
set -euo pipefail
d=$(realpath "$(dirname "$0")")
mkdir "$2"
out=$(realpath "$2")
cp "$1"/{SourceExits,Body,Terminal,Clean,More,Cleanup}.lean "$out"
cp "$d"/{EachOrigin,EachCleanup}.lean "$out"
sed '/^def main /,$d' "$d/ExitStack.lean" >"$out/ExitStack.lean"
(
 cd "$out"
 export LEAN_PATH="$out"
 sha256sum -c <<'HASH'
d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac  SourceExits.lean
c873127b24f5af98deee5ed39eab6c1d8f2994a9ab21de90d1b88914a4d83869  Body.lean
f6c91c2f4341d97fbcf58328b2e3b01f521841544050b221908c459b160febc5  Terminal.lean
8920b306ee7818f5f88e75640be901f6c7f1cc2d2ffd44c2381bfb95eaeb4989  Clean.lean
55b12e5a49fe9ab4e751db3d626dbe09722ef47ce2d4a898360cecfa26fa6a51  More.lean
b9d04b2cd56bf995db71b574bc0379354d7198026339e66dc633e5211777e2c5  Cleanup.lean
HASH
 for mod in SourceExits Body Terminal Clean More Cleanup EachOrigin ExitStack EachCleanup; do
   lean -DmaxHeartbeats=3000000 -o "$mod.olean" "$mod.lean"
 done
) | tee "$out/build.log"
if grep -q sorryAx "$out/build.log"; then exit 1; fi
ruby "$d/exit_stack.rb" "$out"
