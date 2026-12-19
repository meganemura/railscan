#!/bin/bash
set -eu
dest=${1:?fresh directory}
mkdir "$dest"
root="$dest/base"
mkdir "$root"
tar -xf tmp/wbc181c-backup.tar -C "$root" --strip-components=3 wbc181c/sig/sigfactory
for test in config_restore literal_container keyword_sources; do
  ruby "verification/inference/${test}_test.rb"
done
ruby verification/inference/config_restore.rb tmp/wb1522 "$root" tmp/raw181.json test/test_helpers/oauth_test_helper.rb oauth_test_helper oauth/mcp_server configure_mcp_server secret "$dest/config182"
cp -r "$dest/config182"/. "$root"
ruby verification/inference/literal_container.rb tmp/wb1522 "$root" "$dest/config182".json "$dest/lit183"
cp -r "$dest/lit183"/. "$root"
TUPLE=1 ruby verification/inference/keyword_sources.rb tmp/wb1522 "$root" "$dest/lit183".json test/test_helpers/client_metadata_document_test_helper.rb client_metadata_document_test_helper serve_metadata_document "$dest/kw184"
cp -r "$dest/kw184"/. "$root"
cmp "$dest/kw184.json" tmp/kw184.json
