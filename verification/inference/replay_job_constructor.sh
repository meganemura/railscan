#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
cat >"$app/app/services/discount_notice.rb" <<'RB'
class DiscountNotice
  def initialize(record, context, options = {}, &filter)
    @record = record
    @context = context
    @filter = filter
  end
  def current = @record
  def external = @context
end
RB
sed -i '/def encode(row)/i\  def notice(row) = DiscountNotice.new(row, ENV["CONTEXT"])' "$app/app/jobs/notify_job.rb"
sed -i '/route(coupon) unless/i\    notice(coupon)' "$app/app/jobs/notify_job.rb"
cat >> "$app/app/models/coupon.rb" <<'RB'

class Coupon
  def notification = DiscountNotice.new(self, orders) { |item| item }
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
for checker in scarp steep;do
  for mode in off on;do
    JOB_CTOR="$mode" bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" off on "$out/agreement.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-off/5/sig" "$out/$checker-on/5/sig" >"$out/$checker-pos.json"
  bundle exec ruby -Ilib "$dir/job_constructor_test.rb" "$out/overlay" "$out/$checker-on/5/report.json"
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
coupon = Coupon.new
raise unless coupon.notification.current.equal?(coupon)
raise unless NotifyJob.new.send(:notice,coupon).current.equal?(coupon)
raise unless DiscountNotice.allocate.current.nil?
RB
)
