#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
sed -i 's/DiscountNotice.new(row, ENV\["CONTEXT"\])/DiscountNotice.new(row, [row.orders.first!])/' "$app/app/jobs/notify_job.rb"
sed -i 's/def notification = DiscountNotice.new(self, orders) { |item| item }/def notification\n    selected = orders.select { |item| item.id }\n    DiscountNotice.new(self, selected)\n  end/' "$app/app/models/coupon.rb"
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
  for mode in base column;do
    export CTOR_ARRAY=0
    if [[ $mode == column ]];then CTOR_ARRAY=1;fi
    bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" base column "$out/agreement.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-base/5/sig" "$out/$checker-column/5/sig" >"$out/$checker-pos.json"
  bundle exec ruby -Ilib "$dir/constructor_array_test.rb" "$out/overlay" "$out/$checker-column/5/report.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
ruby -rjson - "$out/agreement.json" <<'RB'
audit = JSON.parse(File.read(ARGV.first))
raise unless audit["shared"].map { _1.first[1] }.sort == %w[constructor ivar return]
audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
RB
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
coupon = Coupon.create!(code:"offer",percent:10)
raise unless coupon.notification.external == []
order = Order.create!(customer:Customer.create!(name:"A"),coupon:,total:Money.new(99))
coupon.reload
raise unless coupon.notification.external == [order] && NotifyJob.new.send(:notice,coupon).external == [order]
RB
)
