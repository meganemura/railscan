#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
export LEAN_PATH=$(mktemp -d)
for mod in SourceExits Body Terminal Clean Translation; do
  lean -DmaxHeartbeats=3000000 -o "$LEAN_PATH/$mod.olean" "$mod.lean"
done
lean GemTerminal.lean
lean TailExit.lean
ruby tail_test.rb
ruby gem_more_test.rb
ruby builder_path.rb
ruby gem_sites_test.rb
ruby rack_join.rb "$1" "$LEAN_PATH/report.json"
ruby gem_fixture.rb "$LEAN_PATH/report.json"
echo "$LEAN_PATH"
