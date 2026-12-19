#!/bin/bash
set -eu
dest=${1:?fresh directory}
mkdir "$dest"
ROOT="$dest/base"
mkdir "$ROOT"
tar -xf tmp/wbc164c-backup.tar -C "$ROOT" --strip-components=3 wbc164c/sig/sigfactory
for test in nonempty_exit document_guard guarded_document_exit rescue_join host_lookup request_graph; do
  ruby "verification/inference/${test}_test.rb"
done
unset TRY_EXHAUSTION
ruby verification/inference/nonempty_exit.rb tmp/wb1522 "$ROOT" tmp/exit164b.json app/models/oauth/client_metadata_document.rb oauth/client_metadata_document.rbs tmp/resolution165.rb "$dest/ne166"
cp -r "$dest/ne166"/. "$ROOT"
ruby verification/inference/document_guard.rb tmp/wb1522 "$ROOT" "$dest/ne166".json oauth/client_metadata_document.rbs "$dest/doc167" tmp/align166.json
cp -r "$dest/doc167"/. "$ROOT"
ruby verification/inference/guarded_document_exit.rb tmp/wb1522 "$ROOT" "$dest/doc167".json tmp/align167.json oauth/client_metadata_document.rbs "$dest/shape168"
cp -r "$dest/shape168"/. "$ROOT"
ruby verification/inference/rescue_join.rb tmp/wb1522 "$ROOT" "$dest/shape168".json tmp/align168.json "$dest/resc169"
cp -r "$dest/resc169"/. "$ROOT"
ruby verification/inference/host_lookup.rb tmp/wb1522 "$ROOT" "$dest/resc169".json tmp/wbbase70/full/facts.json "$dest/lookup170b"
cp -r "$dest/lookup170b"/. "$ROOT"
ruby verification/inference/request_graph.rb tmp/wb1522 "$ROOT" "$dest/lookup170b".json "$dest/flow171" tmp/align170.json fc768536cec382514aa36efcb1b17ec7016c602f44d089d17313b0e3105fd5e2 Oauth::Client,resolve,oauth/client/metadata_document/class_methods,app/models/oauth/client/metadata_document.rb Oauth::ClientMetadataDocument,url?,oauth/client_metadata_document,app/models/oauth/client_metadata_document.rb
cp -r "$dest/flow171"/. "$ROOT"
cmp "$dest/flow171.json" tmp/flow171c.json
