#!/usr/bin/env bash
# Run in the sigfactory research checkout with both locked bundles.
set -euo pipefail
s=$(realpath "$1")
base=$(realpath "$2")
attributes=$(realpath "$3")
peer=$(realpath "$4")
main=$(realpath "$5")
d=$(realpath -m "$6")
m=$(realpath "$(dirname "$0")")
mkdir "$d"
unset NOTED
ruby "$peer/downstream.rb" "$s" "$base" "$attributes" "$d/merged"
ruby "$m/rebind.rb" "$s" "$d/merged/sig" "$d/rebound"
ruby "$m/rebind.rb" "$s" "$d/merged/sig" "$d/off" '::Customer#last_order'
diff -qr "$d/off/sig" "$d/merged/sig"
ruby "$m/unsaved.rb" "$d/rebound/sig" "$d/merged/edges.json" "$d/guarded"
ruby "$m/route_set.rb" "$s" "$d/guarded/sig" "$d/routes"
ruby "$m/route_set.rb" "$s" "$d/guarded/sig" "$d/lost-route" route/order_path
diff -qr "$d/lost-route/sig" "$d/guarded/sig"
ruby "$m/inventory.rb" "$s" "$d/routes/sig" >"$d/inventory.json"
(cd "$s"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby "$m/rebind_conformance.rb")
mkdir "$d/probe"
cp -R "$s"/{Steepfile,app,test,.sigfactory} "$d/probe/"
cat >"$d/probe/app/check_unsaved.rb" <<'RUBY'
Order.new.id.value
Order.new(total: nil).total.cents
LineItem.new.unit_price.cents
Order.find(1).total.cents
RUBY
audit_stage() {
  local stage=$1 src=$2
  shift 2
  (cd "$main"; SIGFACTORY_CHECKER="$mode" bundle exec ruby -Ilib "$peer/flow_audit.rb" "$src" "$d/$mode-$stage.json" "$@")
}
for mode in scarp steep; do
  audit_stage merge "$s" "$base" "$d/merged/sig"
  audit_stage guard "$s" "$d/merged/sig" "$d/rebound/sig" "$d/guarded/sig"
  audit_stage probe "$d/probe" "$d/merged/sig" "$d/guarded/sig"
  audit_stage routes "$s" "$base" "$d/guarded/sig" "$d/routes/sig"
done
ruby "$m/transport_check.rb" "$d"
