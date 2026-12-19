#!/usr/bin/env bash
set -eu
d=verification/derive/peer6/m7
lib=tmp/r91/pubapi
for path in activemodel/lib/active_model/callbacks activestorage/lib/active_storage/{engine,service,service/registry,service/disk_service}; do
  f="$lib/${path//\//_}.rb"
  if [ ! -f "$f" ]; then
    curl -fsSL "https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/$path.rb" -o "$f"
  fi
done
export LEAN_PATH=$PWD/$lib
lean "$d/StoragePhase.lean"
ruby "$d/storage_phase.rb" "$@" "$lib"
