#!/usr/bin/env bash
set -eu
d=verification/derive/peer6/m7
lib=tmp/r91/pubapi
mkdir -p "$lib"
for path in activemodel/lib/active_model/secure_password activerecord/lib/active_record/token_for; do
  f="$lib/${path//\//_}.rb"
  if [ ! -f "$f" ]; then
    curl -fsSL "https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/$path.rb" -o "$f"
  fi
done
sed '/^def main/,$d' "$d/ScopedForward.lean" >"$lib/ScopedForward.lean"
(cd "$lib"; lean -o ScopedForward.olean ScopedForward.lean)
export LEAN_PATH=$PWD/$lib
lean "$d/ApiExit.lean"
ruby "$d/api_exit.rb" "$@" "$lib"
