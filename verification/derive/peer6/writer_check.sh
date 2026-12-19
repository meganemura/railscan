#!/bin/bash
set -eu
here=$(cd "$(dirname "$0")" && pwd)
cd "$1"
sha256sum -c <<'HASHES'
100b605b0ef9428af64dde5cb5375ce542a225018ee2379728707b7a9c694b39  Bridge.lean
b459543a50de68bea694c33a67942b021bcf1a0f3e5686e4216545114ddb8539  RubyEval.lean
d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac  SourceExits.lean
HASHES
export LEAN_PATH=$(mktemp -d)
for f in SourceExits RubyEval Bridge; do lean -o "$LEAN_PATH/$f.olean" "$f.lean"; done
lean -R "$here" -o "$LEAN_PATH/Memo.olean" "$here/Memo.lean"
lean "$here/WriterType.lean" >"$LEAN_PATH/out"
grep 'depends on axioms' "$LEAN_PATH/out"
ruby "$here/writer_read.rb" <"$LEAN_PATH/out"
