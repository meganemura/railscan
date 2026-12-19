#!/bin/bash
set -eu
dest=${1:?fresh directory}
mkdir "$dest"
root="$dest/base"
mkdir "$root"
tar -xf tmp/wbc184c-backup.tar -C "$root" --strip-components=3 wbc184c/sig/sigfactory
unset PROJECT_MEMO PROJECT_INSTANCE_READER
for test in positional_sources memo_relation capture_equality normal_predicate; do
  ruby "verification/inference/${test}_test.rb"
done
ruby -r./tmp/delegation188 verification/inference/current_writer_test.rb
ruby verification/inference/positional_sources.rb tmp/wb1522 "$root" tmp/kw184.json "$dest/pos185" client_metadata_document_test_helper,serve_metadata_document client_metadata_document_test_helper,resolve_hosts_to system_test_helper,fill_house_editor
cp -r "$dest/pos185"/. "$root"
ruby verification/inference/memo_relation.rb tmp/wb1522 "$root" "$dest/pos185".json app/controllers/concerns/authentication/token_lookup.rb authentication/token_lookup "$dest/memo187"
cp -r "$dest/memo187"/. "$root"
ruby verification/inference/current_writer.rb tmp/wb1522 "$root" "$dest/memo187".json tmp/wbbase70/full/facts.json current session "$dest/current189"
cp -r "$dest/current189"/. "$root"
ruby verification/inference/capture_equality.rb tmp/wb1522 "$root" "$dest/current189".json tmp/wbbase70/full/facts.json "$dest/normal190"
cp -r "$dest/normal190"/. "$root"
cmp "$dest/normal190.json" tmp/normal190.json
