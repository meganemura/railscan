#!/bin/bash
set -eu
d=${1:?fresh directory}
mkdir "$d"
root="$d/base"
mkdir "$root"
tar -xf tmp/wbc198c-backup.tar -C "$root" --strip-components=3 wbc198c/sig/sigfactory
v=verification/inference
for t in form_exit factory_fallback fallback_storage forwarded_keys erb_block_domain; do
  ruby "$v/${t}_test.rb"
done
ruby "$v/view_binding_gap.rb" tmp/wb1522 tmp/partial198.json tmp/wbbase70/full/facts.json leafables_controller new "$d/gap.json"
ruby "$v/form_exit.rb" tmp/wb1522 "$root" tmp/partial198.json tmp/form200.rb tmp/formtag200.rb "$d/gap.json" "$d/form200out"
apply_stage() {
  cmp "$d/$1.json" "tmp/$1.json"
  cp -r "$d/$1"/. "$root"
}
apply_stage form200out
for n in 200 201; do
  tar -xOf "tmp/wbc${n}c-backup.tar" "wbc${n}c/new.json" >"$d/s$n.json"
done
ruby "$v/factory_fallback.rb" tmp/wb1522 "$root" "$d/form200out.json" "$d/s200.json" tmp/pair200c-after.json "$d/error201"
apply_stage error201
ruby "$v/factory_fallback.rb" tmp/wb1522 "$root" "$d/error201.json" "$d/s201.json" tmp/pair201c-after.json "$d/error202" tmp/{conversions,errors,validations}202.rb
apply_stage error202
ruby "$v/fallback_storage.rb" tmp/wb1522 "$root" "$d/error202.json" "$d/storage203"
apply_stage storage203
ruby "$v/forwarded_keys.rb" tmp/wb1522 "$root" "$d/storage203.json" "$d/rest204"
cmp "$d/rest204.json" tmp/rest204.json
ONLY_DEFAULT=1 ruby "$v/forwarded_keys.rb" tmp/wb1522 "$root" "$d/storage203.json" "$d/rest205"
apply_stage rest205
ruby "$v/erb_block_domain.rb" tmp/wb1522 "$root" "$d/rest205.json" "$d/erb207"
apply_stage erb207
ruby "$v/paired_rendering.rb" tmp/batch207.json
