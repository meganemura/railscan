#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
cat >>"$app/app/models/order.rb" <<'RB'

class Order
  def discount_notice = DiscountNotice.new(coupon, nil)
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile,lib} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
bundle exec ruby "$dir/task_scope.rb" "$out/artifact" "$out/overlay"
export TASK_SCALARS=1
export JOB_PREFIX=prefix JOB_FORWARD=1 JOB_EXIT=graph JOB_EMPTY=1 JOB_RECEIVER=split
export JOB_CTOR=on
for checker in scarp steep;do
  for mode in exact optional;do
    export CTOR_OPTIONAL=0
    if [[ $mode == optional ]];then CTOR_OPTIONAL=1;fi
    bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" exact optional "$out/agreement.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-exact/5/sig" "$out/$checker-optional/5/sig" >"$out/$checker-pos.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
ruby -rjson -r"$dir/constructor_union" - "$out/agreement.json" <<'RB'
audit = JSON.parse(File.read(ARGV.first))
raise unless audit["shared"].map { _1.first[1] }.sort == %w[constructor ivar return]
raise unless audit["shared"].assoc(["::DiscountNotice","constructor",0]).last == "::Coupon?"
audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
ENV["CTOR_OPTIONAL"] = "1"
raise if ConstructorUnion.join(["::Coupon",nil,"::Coupon?"])
raise if ConstructorUnion.join(["::Coupon","::Order?"])
raise if ConstructorUnion.domain("(::Coupon | untyped)",["::Coupon"])
raise if ConstructorUnion.domain("(::Money | nil)",["::Coupon"])
raise unless ConstructorUnion.join(["::Coupon?","::Coupon"]) == "::Coupon?"
RB
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
order = Order.new
raise unless order.discount_notice.current.nil?
coupon = Coupon.new
order.coupon = coupon
raise unless order.discount_notice.current.equal?(coupon)
RB
)
