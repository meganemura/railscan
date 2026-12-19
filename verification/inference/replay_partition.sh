#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
ruby - "$app/app/services/discount_notice.rb" <<'RB'
path = ARGV.fetch(0)
source = File.read(path)
replacement = <<'BODY'
  def dispatch
    left = []
    right = []
    context.each do |row|
      if row.persisted?
        left << row
      else
        right << row
      end
    end
    left.each { |item| deliver(item) }
    right.each { |item| deliver(item) }
    self
  end
BODY
File.write(path, source[0...source.index("  def dispatch")] + replacement + source[source.index("  private")..])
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
export CTOR_READER=1
export READER_KEYS=$(realpath "$3")
export READER_ROOTS=1
for checker in scarp steep;do
  for mode in base split;do
    export READER_PARTITION=0
    if [[ $mode == split ]];then READER_PARTITION=1;fi
    bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" base split "$out/agreement.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-base/5/sig" "$out/$checker-split/5/sig" >"$out/$checker-pos.json"
  bundle exec ruby -Ilib "$dir/partition_inputs_test.rb" "$out/overlay" "$out/$checker-split/5/report.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
ruby -rjson - "$out/agreement.json" <<'RB'
audit = JSON.parse(File.read(ARGV.first))
raise unless audit["shared"].map { _1.first[1] }.tally == {"forward"=>3,"return"=>3}
audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
RB
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
coupon = Coupon.create!(code:"offer",percent:10)
saved = Order.create!(customer:Customer.create!(name:"A"),coupon:,total:Money.new(99))
fresh = Order.new
notice = DiscountNotice.new(coupon,[fresh,saved])
# Observe just the transfer. The unmodified recursion may diverge for
# an unsaved record, and makes no termination claim.
seen = []
notice.define_singleton_method(:deliver) { |item| seen << item }
notice.dispatch
raise unless seen.size == 2 && seen.first.equal?(saved) && seen.last.equal?(fresh)
RB
)
