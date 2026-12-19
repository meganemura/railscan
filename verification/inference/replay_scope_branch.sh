#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
sed -i 's/:billing, -> { joins(:coupon).merge(Coupon.redeemable)/:billing, ->(user) { joins(:coupon).merge(Coupon.redeemable(user))/' "$app/app/models/order.rb"
sed -i 's/:redeemable, -> { where(percent: 50) }/:redeemable, ->(user) { if user\&.admin?; all; else; q = where(percent: 50); user ? q.or(where(id: user)) : q; end }/' "$app/app/models/coupon.rb"
sed -i 's/query = Order.billing/query = Order.billing(@user)/' "$app/app/services/filter_query.rb"
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile,lib} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
bundle exec ruby "$dir/task_scope.rb" "$out/artifact" "$out/overlay"
root="$out/overlay"
export PARAM_CLOSED=1 PARAM_KEYS=1
export PARAM_COUNTS=1
(cd "$app" && COUNT_BOOT="$out/boot.json" RAILS_ENV=development bundle exec ruby bin/rails runner "$dir/count_boot.rb")
export COUNT_BOOT="$out/boot.json"
export COUNT_SCOPES=1
for checker in scarp steep;do
  for mode in control branch;do
    COUNT_BRANCHES=$([[ $mode == branch ]] && echo 1 || echo 0) bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" control branch "$out/audit.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-control/1/sig" "$out/$checker-branch/1/sig" >"$out/$checker-pos.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
COUNT_BRANCHES=1 bundle exec ruby "$dir/scope_branches_test.rb"
