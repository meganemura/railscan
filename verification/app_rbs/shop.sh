#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
export LEAN_PATH
LEAN_PATH=$(realpath "${1:?output of run.sh}")
checked=$(realpath "${2:?portable/checked directory from shop smoke}")
finder=$(realpath "${3:?directory containing tmp/driver.rb from 1523}")
m=verification/app_rbs
(cd test/fixture/shop && RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment \
  "$finder/tmp/driver.rb" "$LEAN_PATH/finder.json")
lean -o "$LEAN_PATH/Shop.olean" "$m/Shop.lean"
ruby "$m/shop.rb" "$checked" "$LEAN_PATH/app.json" "$LEAN_PATH/finder.json" >"$LEAN_PATH/Actual.lean"
lean "$LEAN_PATH/Actual.lean"
echo PASS
