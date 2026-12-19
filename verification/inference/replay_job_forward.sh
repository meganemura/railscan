#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
sed -i '/@cursor = cursor/a\    route(coupon) unless bypass?(coupon)' "$app/app/jobs/notify_job.rb"
sed -i '$d' "$app/app/jobs/notify_job.rb"
cat >>"$app/app/jobs/notify_job.rb" <<'RB'
  private
  def bypass?(value) = value.orders.empty?
  def route(value)
    return encode(value) if value.code
    retry_route(value)
  end
  def retry_route(other)
    raise ArgumentError unless other.code
    route(other)
  end
  def encode(row) = row.percent
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile,lib} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
bundle exec ruby "$dir/task_scope.rb" "$out/artifact" "$out/overlay"
export TASK_SCALARS=1
export JOB_PREFIX=prefix
for checker in scarp steep;do
  for mode in single forward graph empty;do
    export JOB_FORWARD=1 JOB_EXIT=graph JOB_EMPTY=0
    case "$mode" in
      single) JOB_FORWARD=0; JOB_EXIT=off;;
      forward) JOB_EXIT=off;;
      empty) JOB_EMPTY=1;;
    esac
    bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
unset JOB_EMPTY
for mode in forward graph empty;do
  ruby "$dir/delivery_audit.rb" "$out" single "$mode" "$out/$mode.json"
done
for checker in scarp steep;do
  bundle exec ruby "$dir/job_forward_test.rb" "$out/overlay" "$out/$checker-graph/5"
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-single/5/sig" "$out/$checker-empty/5/sig" >"$out/$checker-pos.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
ruby -rjson - "$out" <<'RB'
{"forward"=>5,"graph"=>7,"empty"=>8}.each do |mode,n|
  audit = JSON.parse(File.read("#{ARGV.first}/#{mode}.json"))
  raise unless audit["shared"].size == n
  audit["results"].each do |r|
    raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?)
  end
end
RB
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
coupon = Coupon.create!(code:"offer",percent:10)
job = NotifyJob.new
raise unless job.send(:bypass?,coupon).equal?(true)
Order.create!(customer:Customer.create!(name:"A"),coupon:,total:Money.new(99))
coupon.reload
raise unless job.send(:bypass?,coupon).equal?(false)
raise unless job.send(:retry_route,coupon) == 10
begin
  job.send(:route,Coupon.new)
  raise "expected ArgumentError"
rescue ArgumentError
end
RB
)
