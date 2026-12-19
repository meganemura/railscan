#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
sed -i '/^class Coupon < ApplicationRecord/a\  scope :search, ->(term) { joins("JOIN lookup ON lookup.id = coupons.id").where("lookup.term = ?", term) }' "$app/app/models/coupon.rb"
sed -i '/^  def simple/,/^  end/d' "$app/app/services/filter_query.rb"
cat >>"$app/app/services/filter_query.rb" <<'RB'
class FilterQuery
  def simple
    query = Order.billing(@user)
    values = [:one, :two]
    values.each do |item|
      return invalidate if item.nil?
      query.merge!(Coupon.joins(:orders).where(orders: {id: 2}))
      query.merge!(Coupon.search(item.to_s))
      query.merge!(Coupon.where(id: 1).or(Coupon.where(id: 2)))
    end
    query.joins!("JOIN (SELECT id FROM orders GROUP BY id) ids ON ids.id = orders.id") if @limit
    @results_count = query.dup.count
    query
  end
end
RB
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
export COUNT_BRANCHES=1
export QUERY_EFFECTS=1
for checker in scarp steep;do
  for mode in control checked;do
    COUNT_REGION=$([[ $mode == checked ]] && echo 1 || echo 0) bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" control checked "$out/audit.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-control/1/sig" "$out/$checker-checked/1/sig" >"$out/$checker-pos.json"
  bundle exec ruby -Ilib "$dir/count_region_test.rb" "$root" "$out/$checker-checked/1/report.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
