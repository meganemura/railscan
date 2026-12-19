#!/usr/bin/env bash
set -eu
d=verification/derive/peer6/m7
lib=tmp/r91/macroproof
sed '/^def main/,$d' "$d/GeneratedStatus.lean" >"$lib/GeneratedStatus.lean"
(cd "$lib"; lean -o GeneratedStatus.olean GeneratedStatus.lean)
export LEAN_PATH=$PWD/$lib
lean "$d/StatusCaller.lean"
ruby "$d/status_caller.rb" "$@"
