#!/bin/bash
set -eu
dest=${1:?fresh directory}
mkdir "$dest"
base="$dest/base"
mkdir "$base"
tar -xf tmp/wbc171c-backup.tar -C "$base" --strip-components=3 wbc171c/sig/sigfactory
unset PROJECT_READER
for test in constructor_field strict_path duration_flow; do
  ruby "verification/inference/${test}_test.rb"
done
ruby verification/inference/constructor_field.rb tmp/wb1522 "$base" tmp/flow171c.json tmp/align171.json oauth/client_metadata_document "$dest/field"
cp -r "$dest/field/." "$base"
ruby verification/inference/strict_path.rb tmp/wb1522 "$base" "$dest/field.json" tmp/align171.json oauth/client_metadata_document "$dest/strict"
cp -r "$dest/strict/." "$base"
ruby verification/inference/duration_flow.rb tmp/wb1522 "$base" "$dest/strict.json" oauth/client_metadata_document tmp/duration175.rb "$dest/dur"
cmp "$dest/dur.json" tmp/dur175.json
