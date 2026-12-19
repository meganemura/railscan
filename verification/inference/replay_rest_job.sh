#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
cat >"$app/app/jobs/batch_job.rb" <<'RB'
class BatchJob < ActiveJob::Base
  def perform(*coupons)
    coupons.each { |coupon| deliver(coupon) }
  end

  def deliver(coupon)
    notify(coupon)
  end

  def notify(coupon)
    coupon.persisted?
  end
end
RB
cat >"$app/app/services/enqueue_batch.rb" <<'RB'
class EnqueueBatch
  def submit
    BatchJob.perform_later(Coupon.first!, Coupon.last!)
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
for checker in scarp steep;do
  bash "$dir/delivery_run.sh" "$root" "$checker" control "$out/$checker-control" >"$out/$checker-control.log"
  for mode in seed public api;do
    export REST_JOB=1 REST_PUBLIC=0 REST_PERSISTED=0
    if [[ $mode != seed ]];then REST_PUBLIC=1;fi
    if [[ $mode == api ]];then REST_PERSISTED=1;fi
    bash "$dir/delivery_run.sh" "$root" "$checker" rest_batch "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
for mode in seed public api;do
  ruby "$dir/delivery_audit.rb" "$out" control "$mode" "$out/$mode.json"
  for checker in scarp steep;do
    latest=$(find "$out/$checker-$mode" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
    bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-control/0/sig" "$latest/sig" >"$out/$checker-$mode.json"
    REST_JOB=1 bundle exec ruby -Ilib "$dir/rest_job_test.rb" "$root" "$latest/report.json"
  done
  cmp "$out/scarp-$mode.json" "$out/steep-$mode.json"
done
