#!/usr/bin/env bash
# Original clean shop, dsl_matrix output, main checkout, flow_audit.rb, new directory
set -euo pipefail
f=$(cd "$(dirname "$0")" && pwd)
s=$(realpath "$1")
b=$(realpath "$2")
main=$(realpath "$3")
audit=$(realpath "$4")
mkdir "$5"
d=$(realpath "$5")
lean "$f/Composition.lean"
(cd "$s"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby "$f/sql_exits.rb") >"$d/sql.log"
(cd "$s"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby "$f/money_exits.rb") >"$d/exits.log"
ruby "$f/compose.rb" "$s" "$b/parents" "$d/checked"
ruby "$f/compose_replay.rb" "$s" "$b/parents" "$d/checked"
for n in Order LineItem slot cents sku cast deserialize ungrouped extension customer; do
  ruby "$f/compose.rb" "$s" "$b/parents" "$d/lost$n" "$n"
done
ruby "$f/compose_views.rb" "$s" "$d"
(
  cd "$main"
  unset NOTED
  for reader in scarp steep; do
    SIGFACTORY_CHECKER=$reader bundle exec ruby -Ilib "$audit" "$b/focus" "$d/$reader-verified.json" \
      "$d/checked/sig" "$d/without" "$d/protocol" "$d/lostOrder/sig"
  done
)
ruby "$f/compose_audit.rb" "$b" "$d"
ruby "$f/sql_check.rb" "$d"
