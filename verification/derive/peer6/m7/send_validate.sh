#!/usr/bin/env bash
set -euo pipefail
r=$1
out=$2
mkdir "$out"
echo "e07725c554aa96b54cd5a1f2a2a1532fbdabeeafacf2d720a260cb4d88860036  $r/si.rb" | sha256sum -c -
mkdir "$out/api"
printf 'class ::ActiveSupport::StringInquirer < ::String\nend\n' > "$out/api/inquirer.rbs"
for x in reqall2/merge sends1/cache noflash1; do
  name=${x##*/}
  code=0
  rbs -r logger -r forwardable -r tempfile -I "$out/api" -I "$r/$x/sig" validate >"$out/$name.log" 2>&1 || code=$?
  test "$code" -eq 1
  grep 'ERROR -- rbs:' "$out/$name.log" | sed "s|^.*$r/$x/sig/||" | sort >"$out/$name.errors"
  wc -l "$out/$name.errors"
  cmp "$out/merge.errors" "$out/$name.errors"
done
