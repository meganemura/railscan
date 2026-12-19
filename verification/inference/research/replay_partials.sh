#!/bin/bash
set -eu
dest=${1:?fresh directory}
mkdir "$dest"
root="$dest/base"
mkdir "$root"
tar -xf tmp/wbc195c-backup.tar -C "$root" --strip-components=3 wbc195c/sig/sigfactory
for test in controller_fields erb_keywords erb_forward partial_receiver; do
  ruby "verification/inference/${test}_test.rb"
done
ruby verification/inference/controller_fields.rb tmp/wb1522 "$root" tmp/chain195.json tmp/wbbase70/full/facts.json "$dest/fields196"
cp -r "$dest/fields196"/. "$root"
ruby verification/inference/erb_forward.rb tmp/wb1522 "$root" "$dest/fields196".json books_helper "$dest/erb197"
cp -r "$dest/erb197"/. "$root"
ruby verification/inference/partial_receiver.rb tmp/wb1522 "$root" "$dest/erb197".json tmp/wbbase70/full/facts.json set_book_leaf leafables_controller set_leaf set_leafable leaf "$dest/partial198" books_helper,link_to_previous_leafable books_helper,link_to_next_leafable leaves_helper,leaf_nav_tag
cp -r "$dest/partial198"/. "$root"
cmp "$dest/partial198.json" tmp/partial198.json
ruby verification/inference/paired_rendering.rb tmp/batch198.json
