#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
m=$PWD/verification/app_rbs
main=$(realpath "${1:?isolated main archive ea8278c2}")
five=$(realpath "${2:?directory containing factory_facts.rb}")
mkdir -p tmp
out=$(mktemp -d "$PWD/tmp/shipment.XXXXXX")
echo "$out"
export BUNDLE_FROZEN=true
(cd "$main/test/fixture/shop"
 DATABASE_URL=sqlite3::memory: RAILS_ENV=test bundle exec ruby -r./config/environment \
   "$m/shipment.rb" "$five/factory_facts.rb" "$out/keys.json" >"$out/keys.tsv")
(cd "$main"
 bundle exec ruby -Ilib "$m/use.rb" test/fixture/shop "$five/factory_facts_overlay.rb" "$out/keys.tsv" "$out/types.json")
export LEAN_PATH="$out"
lean -o "$out/Key.olean" "$m/Key.lean"
ruby "$m/keys.rb" "$out" >"$out/Observed.lean"
lean "$out/Observed.lean"
echo PASS
