#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
cat >"$app/app/services/enqueue_batch.rb" <<'RB'
class EnqueueBatch
  def submit
    @record = Coupon.first!.orders.build
    if @record.save
      BatchJob.perform_later(@record)
    end
  end

  def reset
    @record = nil
  end
end
RB
sed -i "s/deliver(coupon)/deliver(coupon, context)/g; s/def deliver(coupon, context)/def context = @external\n  def deliver(coupon, context)/" "$app/app/jobs/batch_job.rb"
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile,lib} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
bundle exec ruby "$dir/task_scope.rb" "$out/artifact" "$out/overlay"
root="$out/overlay"
export REST_JOB=1 REST_PUBLIC=1 REST_PERSISTED=1
export SAVED_DELIVERY=1
for checker in scarp steep;do
  for mode in control association slots;do
    export SAVED_ASSOCIATION=0 REST_SLOTS=0
    if [[ $mode != control ]];then SAVED_ASSOCIATION=1;fi
    if [[ $mode == slots ]];then REST_SLOTS=1;fi
    bash "$dir/delivery_run.sh" "$root" "$checker" rest_batch "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
for mode in association slots;do
  ruby "$dir/delivery_audit.rb" "$out" control "$mode" "$out/$mode.json"
  for checker in scarp steep;do
    latest=$(find "$out/$checker-$mode" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
    bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-control/0/sig" "$latest/sig" >"$out/$checker-$mode.json"
    if [[ $mode == slots ]];then
      SAVED_ASSOCIATION=1 bundle exec ruby -Ilib "$dir/association_job_test.rb" "$root" "$latest/report.json"
    fi
  done
  cmp "$out/scarp-$mode.json" "$out/steep-$mode.json"
done
