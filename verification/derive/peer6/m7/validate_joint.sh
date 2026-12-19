#!/usr/bin/env bash
set -euo pipefail
r=$1
out=$2
d=$(dirname "$0")
ruby "$d/external_names.rb" "$r" verification/targets/writebook/Gemfile.lock "$out"
libs=(logger forwardable tempfile erb json net-http timeout uri socket openssl)
args=()
for lib in "${libs[@]}"; do args+=(-r "$lib"); done
for arm in reqall2/merge sends1/cache noflash1; do
  name=${arm##*/}
  rbs "${args[@]}" -I "$out/api" -I "$r/$arm/sig" validate >"$out/$name.log" 2>&1
  echo "$name validated"
done
for arm in reqall2/merge sends1/cache noflash1; do
  name=${arm##*/}
  dest="$out/$name"
  mkdir "$dest"
  cp -R "$r/$arm/sig" "$dest/"
  cp "$r/$arm/certificate.json" "$dest/"
  cp "$out/api/external.rbs" "$dest/sig/_external_names.rbs"
  ruby "$d/effective.rb" "$dest" "$dest/effective" "${libs[@]}"
  cmp "$r/reqall2/merge/effective/effective.json" "$dest/effective/effective.json"
done
