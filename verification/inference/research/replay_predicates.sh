#!/bin/bash
set -eu
dest=${1:?fresh directory}
mkdir "$dest"
root="$dest/base"
mkdir "$root"
tar -xf tmp/wbc175c-backup.tar -C "$root" --strip-components=3 wbc175c/sig/sigfactory
for test in boolean_chain record_owner request_graph; do
  ruby "verification/inference/${test}_test.rb"
done
ruby verification/inference/boolean_chain.rb tmp/wb1522 "$root" tmp/dur175.json "$dest/bool176"
cp -r "$dest/bool176"/. "$root"
FACTS=tmp/wbbase70/full/facts.json ruby verification/inference/request_graph.rb tmp/wb1522 "$root" "$dest/bool176".json "$dest/mod177" tmp/align176.json none Oauth::Pkce,valid_challenge?,oauth/pkce,app/models/oauth/pkce.rb Oauth::McpServer,audience_for,oauth/mcp_server,app/models/oauth/mcp_server.rb
cp -r "$dest/mod177"/. "$root"
ruby verification/inference/request_graph.rb tmp/wb1522 "$root" "$dest/mod177".json "$dest/dev178" tmp/align177.json none Oauth::DeviceGrant,find_pending_by_user_code,oauth/device_grant,app/models/oauth/device_grant.rb
cp -r "$dest/dev178"/. "$root"
ruby verification/inference/record_owner.rb tmp/wb1522 "$root" "$dest/dev178".json tmp/wbbase70/full/facts.json "$dest/shadow180"
FACTS=tmp/wbbase70/full/facts.json ruby verification/inference/request_graph.rb tmp/wb1522 "$root" "$dest/dev178".json "$dest/raw181" tmp/align178.json none Oauth::McpServer,authenticates?,oauth/mcp_server,app/models/oauth/mcp_server.rb
cp -r "$dest/raw181"/. "$root"
cmp "$dest/raw181.json" tmp/raw181.json
cmp "$dest/shadow180.json" tmp/shadow180.json
