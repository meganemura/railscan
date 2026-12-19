#!/usr/bin/env bash
set -euo pipefail
r=$1
out=$2
d=$(dirname "$0")
mkdir "$out"
rev=f8a0890dc6afe54c00f763dbcd192146f77382a7
git show "$rev:lib/sigfactory/init.rb" > "$out/init.rb"
git show "$rev:lib/sigfactory/contracts.json" > "$out/contracts.json"
ruby "$d/rebuild_inputs.rb" "$r/wbfacts.json" verification/targets/writebook "$r/external3/api/external.rbs" "$out"
mapfile -t libs < "$out/libs"
args=()
for l in "${libs[@]}";do args+=(-r "$l");done
for arm in reqall2/merge sends1/cache noflash1;do
  dest="$out/${arm##*/}"
  mkdir "$dest"
  cp -R "$r/$arm/sig" "$dest/"
  cp "$r/$arm/certificate.json" "$dest/"
  cp "$out/api/names.rbs" "$dest/sig/_external_names.rbs"
  rbs "${args[@]}" -I "$dest/sig" validate
  ruby "$d/effective.rb" "$dest" "$dest/effective" "${libs[@]}"
  cmp "$r/reqall2/merge/effective/effective.json" "$dest/effective/effective.json"
done
