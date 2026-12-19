#!/bin/bash
set -eu
d=$(realpath "${1:?fresh directory}")
mkdir "$d"
root="$d/base"
mkdir "$root"
tar -xf tmp/wbc215c-backup.tar -C "$root" --strip-components=3 wbc215c/sig/sigfactory
v=verification/inference
for t in block_instantiation exit_union_audit adapter_collections core_writer tap_storage; do
  ruby "$v/${t}_test.rb"
done
apply_stage() {
  cmp "$d/$1.json" "tmp/$1.json"
  cp -r "$d/$1"/. "$root"
}
boot=tmp/wbbase70/full/facts.json
(cd tmp/f2f1522 && bundle exec ruby ../../verification/inference/block_instantiation.rb ../wb1522 ../nested215.json ../cut215.json "$root" "$d/inst216.json")
cmp "$d/inst216.json" tmp/inst216.json
ruby "$v/terminal_scan.rb" tmp/wb1522 "$root" tmp/nested215.json "$d/inst216.json" test/test_helpers/client_metadata_document_test_helper.rb serve_metadata_document "$d/terminal217"
apply_stage terminal217
ruby "$v/exit_union_audit.rb" "$d/terminal217.json" tmp/batch217.json "$d/union217.json"
cmp "$d/union217.json" tmp/union217.json
ruby "$v/adapter_collections.rb" tmp/wb1522 "$root" "$d/terminal217.json" "$boot" "$d/stores218"
apply_stage stores218
ruby "$v/core_writer.rb" tmp/wb1522 "$root" "$d/stores218.json" "$boot" "$d/identity219"
apply_stage identity219
for n in 219 220; do
  tar -xOf "tmp/wbc${n}c-backup.tar" "wbc${n}c/new.json" >"$d/s$n.json"
done
DIRECT_OWNER_ONLY=1 ruby "$v/tap_storage.rb" tmp/wb1522 "$root" "$d/identity219.json" "$d/s219.json" tmp/pair219c-after.json "$d/tap220"
apply_stage tap220
ruby "$v/tap_storage.rb" tmp/wb1522 "$root" "$d/tap220.json" "$d/s220.json" tmp/pair220c-after.json "$d/tap221"
apply_stage tap221
ruby "$v/exit_credit.rb" tmp/batch221.json "$d/union217.json" "$d/credit221.json"
cmp "$d/credit221.json" tmp/credit221.json
ruby "$v/self_literals_test.rb"
tar -xOf tmp/wbc221c-backup.tar wbc221c/new.json >"$d/s221.json"
ruby "$v/self_literals.rb" tmp/wb1522 "$root" "$d/tap221.json" "$boot" "$d/s221.json" tmp/pair221c-after.json "$d/self222"
apply_stage self222
ruby "$v/exit_credit.rb" tmp/batch222.json "$d/union217.json" "$d/credit222.json"
cmp "$d/credit222.json" tmp/credit222.json
