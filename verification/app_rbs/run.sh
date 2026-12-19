#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
one=$(realpath "${1:?directory containing RouteCall.lean}")
four=$(realpath "${2:?directory containing sites/check.sh (sites)}")
five=$(realpath "${3:?directory containing factory_facts.rb}")
root=$(realpath "${4:-verification/targets/lobsters}")
m=verification/app_rbs
mkdir -p tmp
out=$(mktemp -d "$PWD/tmp/app-rbs.XXXXXX")
echo "$out"
export LEAN_PATH="$out"
pin() { test "$(git hash-object "$1")" = "$2" || { echo "Changed input $1" >&2; exit 1; }; }
pin "$one/RouteCall.lean" f1b71840962aa92a59c0a4bd153ad09d10ece389
pin "$five/factory_facts.rb" 0599a406c3fffd75843a7b059b586b359aff2e56
pin "$five/factory_facts_overlay.rb" ba1a6855f2896952fbace8f72d00f7f92625372c
pin "$four/domain_trial.rb" 96896798994be16492649214278c606644ff76d8
for file in verification/flow/{Minimality,Flow,Rename} "$one/RouteCall" "$m/Certificate" "$m/Replay" "$m/Returns"; do
  lean -o "$out/${file##*/}.olean" "$file.lean"
done
(cd test/fixture/shop && RAILS_ENV=development DATABASE_URL=sqlite3::memory: \
  bundle exec ruby -r./config/environment "$one/route_shop.rb" "$out/app.lean" >"$out/app.json")
lean "$out/app.lean"
ruby "$four/sites.rb" "$root" "$four/targets.json" >"$out/sites.json"
ruby "$m/literals.rb" "$out/sites.json" "$root" >"$out/Literals.lean"
lean "$out/Literals.lean"
ruby "$m/transient.rb" "$four/domain_trial.rb" "$root"
ruby "$four/withdraw.rb" "$root" "$four/targets.json" >"$out/withdraw.json"
ruby "$m/graph.rb" "$out/withdraw.json" "$out/sites.json" "$out/graph"
lean --run "$m/Withdraw.lean" "$out"/graph{,.omit,.invent,.cycle}
ruby "$four/compare.rb" "$root" >"$out/compare.jsonl"
ruby "$four/callback_trial.rb" "$root" >"$out/callback.json"
for mode in plain old new lexical; do
  ruby "$m/probe.rb" "$four/domain_trial.rb" "$root" "$five/factory_facts.rb" "$mode" >"$out/$mode.tsv"
  grep -Fxq $'domain\tDomain\tdefault\tsave!\t\tFactoryBot::Strategy::Create' "$out/$mode.tsv"
  cmp "$out/plain.tsv" "$out/$mode.tsv"
done
rbs="$out/sig/sigfactory/factory_bot/syntax/methods.rbs"
mkdir -p "$(dirname "$rbs")"
printf 'module FactoryBot::Syntax::Methods\nend\n' >"$rbs"
ruby "$five/factory_facts_overlay.rb" "$out" "$out/plain.tsv"
bundle exec ruby -Ilib "$m/checkers.rb" "$rbs" "$out/limited"
ruby "$m/emit.rb" "$rbs" "$out/compare.jsonl" "$out/app.json" "$out/limited" >"$out/Cases.lean"
lean "$out/Cases.lean"
echo PASS
