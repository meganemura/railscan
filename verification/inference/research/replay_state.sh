#!/bin/bash
set -eu
dest=${1:?fresh directory}
mkdir "$dest"
root="$dest/base"
mkdir "$root"
tar -xf tmp/wbc190c-backup.tar -C "$root" --strip-components=3 wbc190c/sig/sigfactory
for test in memo_state tagged_memo assignment_fixpoint callback_chain; do
  ruby "verification/inference/${test}_test.rb"
done
ruby verification/inference/tagged_memo.rb tmp/wb1522 tmp/normal190.json app/controllers/concerns/authentication.rb authenticated_by oauth_token "$dest/state191.json"
cmp "$dest/state191.json" tmp/state191.json
ln -s "$PWD/verification/inference/aligned_exit.rb" "$dest/aligned_exit.rb"
git show 9bb91c4c:verification/inference/assignment_fixpoint.rb >"$dest/assignment_fixpoint.rb"
ruby "$dest/assignment_fixpoint.rb" tmp/wb1522 "$root" tmp/normal190.json tmp/cookies192.rb app/controllers/concerns/authentication.rb authentication "$dest/cookie192"
cp -r "$dest/cookie192"/. "$root"
git show 2eca62eb:verification/inference/assignment_fixpoint.rb >"$dest/assignment_fixpoint.rb"
ruby "$dest/assignment_fixpoint.rb" tmp/wb1522 "$root" "$dest/cookie192".json tmp/cookies192.rb app/controllers/concerns/authentication.rb authentication "$dest/logic193"
cp -r "$dest/logic193"/. "$root"
ruby verification/inference/assignment_fixpoint.rb tmp/wb1522 "$root" "$dest/logic193".json tmp/cookies192.rb app/controllers/pages_controller.rb pages_controller "$dest/page194"
cp -r "$dest/page194"/. "$root"
ruby verification/inference/assignment_fixpoint.rb tmp/wb1522 "$root" "$dest/page194".json tmp/cookies192.rb app/controllers/books/bookmarks_controller.rb books/bookmarks_controller "$dest/book194"
cp -r "$dest/book194"/. "$root"
ruby verification/inference/callback_chain.rb tmp/wb1522 "$root" "$dest/book194".json app/controllers/concerns/book_scoped.rb set_book "$dest/chain195"
cp -r "$dest/chain195"/. "$root"
cmp "$dest/chain195.json" tmp/chain195.json
