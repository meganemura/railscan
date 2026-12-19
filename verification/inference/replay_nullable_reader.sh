#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
sed -i '$d' "$app/app/services/discount_notice.rb"
cat >>"$app/app/services/discount_notice.rb" <<'RB'
  attr_reader :record, :context
  def percentage = record&.percent
  def size = context&.size
  def first = context&.first
  def copy = record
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
export CTOR_ARRAY=1
export CTOR_CACHE=1
for checker in scarp steep;do
  for mode in base reader;do
    export NULLABLE_READER=0
    if [[ $mode == reader ]];then NULLABLE_READER=1;fi
    bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" base reader "$out/agreement.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-base/5/sig" "$out/$checker-reader/5/sig" >"$out/$checker-pos.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
ruby -rjson - "$out/agreement.json" <<'RB'
audit = JSON.parse(File.read(ARGV.first))
raise unless audit["shared"].map { _1.first[1] }.tally == {"reader"=>2,"return"=>4}
audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
RB
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
coupon = Coupon.create!(code:"offer",percent:10)
notice = DiscountNotice.allocate
raise unless %i[percentage size first copy].all? { notice.public_send(_1).nil? }
raise unless coupon.notification.first.nil?
order = Order.create!(customer:Customer.create!(name:"A"),coupon:,total:Money.new(99))
n = Coupon.find(coupon.id).notification
raise unless n.first == order && n.percentage == 10 && n.size == 1 && n.copy == coupon
RB
)
for checker in scarp steep;do
  bundle exec ruby -Ilib "$dir/reader_guard_test.rb" "$out/overlay" "$out/$checker-reader/5/report.json"
done
