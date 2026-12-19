#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/assoc_many.rb" "$o"
lean --run "$d/AssocMany.lean" "$o"
ruby "$d/assoc_many_read.rb" "$o"
for file in "$o"/collections-{true,false}-{true,false}.rbs;do rbs -I "$file" validate;done
sha256sum "$o"/{many.json,many_skips.json,collections-true-true.rbs}
rbs -I "$o/collections.rbs" validate
sha256sum "$o"/{many_proxy.json,collections.rbs}
