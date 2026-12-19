#!/bin/bash
set -eu
here=$(cd "$(dirname "$0")" && pwd)
cd "$1"
sha256sum -c <<'HASHES'
c150e33ef7ac6f911f693b57a1947b572ac9dcfcd97ee3011770fef1052968a9  Bridge.lean
dbbc77b0dbfa535c4238be4ffe87da247a7057900b4f65494b12eccb5484c29c  RubyEval.lean
d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac  SourceExits.lean
HASHES
export LEAN_PATH=$(mktemp -d)
for f in SourceExits RubyEval Bridge; do lean -o "$LEAN_PATH/$f.olean" "$f.lean"; done
lean "$here/Memo.lean"
lean -R "$here" -o "$LEAN_PATH/Lift.olean" "$here/Lift.lean" >"$LEAN_PATH/report"
ruby "$here/read_lift.rb" <"$LEAN_PATH/report"
lean "$here/Loose.lean" >"$LEAN_PATH/loose"
ruby "$here/read_lift.rb" loose <"$LEAN_PATH/loose"
lean "$here/Mixed.lean" >"$LEAN_PATH/mixed"
ruby "$here/read_lift.rb" mixed <"$LEAN_PATH/mixed"
