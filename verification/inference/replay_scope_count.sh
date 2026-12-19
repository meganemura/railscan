#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
sed -i '/^class Order < ApplicationRecord/a\  scope :billing, -> { joins(:coupon).merge(Coupon.redeemable).preload(:coupon) }' "$app/app/models/order.rb"
sed -i '/^class Coupon < ApplicationRecord/a\  scope :redeemable, -> { where(percent: 50) }' "$app/app/models/coupon.rb"
sed -i 's/query = Order.where(status: "paid")/query = Order.billing/' "$app/app/services/filter_query.rb"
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
for checker in scarp steep;do
  for mode in control scope;do
    COUNT_SCOPES=$([[ $mode == scope ]] && echo 1 || echo 0) bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" control scope "$out/audit.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-control/1/sig" "$out/$checker-scope/1/sig" >"$out/$checker-pos.json"
  COUNT_SCOPES=1 bundle exec ruby -Ilib "$dir/count_scope_graph_test.rb" "$root" "$out/$checker-scope/1/report.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
