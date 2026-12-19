#!/bin/bash
set -eu
d=${1:?fresh directory}
mkdir "$d"
root="$d/base"
mkdir "$root"
tar -xf tmp/wbc207c-backup.tar -C "$root" --strip-components=3 wbc207c/sig/sigfactory
v=verification/inference
for t in normal_reflection form_yield_domain super_contract class_cell adapter_yield adapter_backflow nested_adapter; do
  ruby "$v/${t}_test.rb"
done
apply_stage() {
  cmp "$d/$1.json" "tmp/$1.json"
  cp -r "$d/$1"/. "$root"
}
boot=tmp/wbbase70/full/facts.json
ruby "$v/normal_reflection.rb" tmp/wb1522 "$root" tmp/erb207.json "$boot" lib/rails_ext/action_text_has_markdown.rb markdown_area uploads_signed_id_for "$d/normal208"
apply_stage normal208
ruby "$v/form_yield_domain.rb" tmp/wb1522 "$root" "$d/normal208.json" "$boot" app/models/leaf.rb app/models/leafable.rb app/controllers/concerns/set_book_leaf.rb uploads_signed_id_for "$d/yield209"
cmp "$d/yield209.json" tmp/yield209.json
ruby "$v/super_contract.rb" tmp/wb1522 "$root" "$d/normal208.json" "$boot" tmp/permit210.rb tmp/css210.rb "$d/super210"
apply_stage super210
ruby "$v/class_cell.rb" tmp/wb1522 "$root" "$d/super210.json" "$d/access211"
apply_stage access211
ruby "$v/adapter_yield.rb" tmp/wb1522 "$root" "$d/access211.json" "$d/yield212"
apply_stage yield212
for n in 212 214; do
  tar -xOf "tmp/wbc${n}c-backup.tar" "wbc${n}c/new.json" >"$d/s$n.json"
done
ruby "$v/paired_block_audit.rb" tmp/wb1522 "$d/yield212.json" "$d/s212.json" tmp/pair212c-after.json "$d/block.json"
cmp "$d/block.json" tmp/block212b.json
ruby "$v/adapter_backflow.rb" tmp/wb1522 "$root" "$d/yield212.json" "$d/s212.json" tmp/pair212c-after.json "$d/back213"
cmp "$d/back213/client_metadata_document_test_helper/fake_http.rbs" tmp/back213/client_metadata_document_test_helper/fake_http.rbs
HOLD_POSITION=0 ruby "$v/adapter_backflow.rb" tmp/wb1522 "$root" "$d/yield212.json" "$d/s212.json" tmp/pair212c-after.json "$d/back214"
apply_stage back214
ruby "$v/nested_adapter.rb" tmp/wb1522 "$root" "$d/back214.json" "$d/s214.json" tmp/pair214c-after.json "$d/nested215"
apply_stage nested215
ruby "$v/block_origin_cut_test.rb"
if [ -d tmp/wbc215c ]; then
  cp tmp/wbc215c/new.json "$d/s215.json"
else
  tar -xOf tmp/wbc215c-backup.tar wbc215c/new.json >"$d/s215.json"
fi
ruby "$v/block_origin_cut.rb" tmp/wb1522 "$d/nested215.json" "$d/s215.json" tmp/pair215c-after.json tmp/batch215.json "$d/cut.json"
cmp "$d/cut.json" tmp/cut215.json
ruby "$v/paired_rendering.rb" tmp/batch215.json
