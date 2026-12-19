#!/bin/bash
set -eu
here=$(dirname "$(realpath "$0")")
export LEAN_PATH=$(mktemp -d)
cd "$here"
for f in SourceExits Body RecordHeap; do lean -o "$LEAN_PATH/$f.olean" "$f.lean"; done
lean Saved.lean
lean -o "$LEAN_PATH/Rules.olean" Rules.lean
lean Revised.lean
lean Scoped.lean
lean Commit.lean
BUNDLE_GEMFILE="${BUNDLE_GEMFILE:-$PWD/../../test/fixture/shop/Gemfile}" bundle exec ruby scoped_test.rb
BUNDLE_GEMFILE="${BUNDLE_GEMFILE:-$PWD/../../test/fixture/shop/Gemfile}" bundle exec ruby commit_test.rb
BUNDLE_GEMFILE="${BUNDLE_GEMFILE:-$PWD/../../test/fixture/shop/Gemfile}" bundle exec ruby rules_test.rb
BUNDLE_GEMFILE="${BUNDLE_GEMFILE:-$PWD/../../test/fixture/shop/Gemfile}" bundle exec ruby proxy_test.rb
ruby nil_sites_test.rb
BUNDLE_GEMFILE="${BUNDLE_GEMFILE:-$PWD/../../test/fixture/shop/Gemfile}" bundle exec ruby record_test.rb
BUNDLE_GEMFILE="${BUNDLE_GEMFILE:-$PWD/../../test/fixture/shop/Gemfile}" bundle exec ruby saved_test.rb
ruby boot_test.rb
if [ "$#" -gt 0 ]; then ruby boot_replay.rb "$@"; fi
