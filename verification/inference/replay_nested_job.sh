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
  def perform(*orders)
    orders.each do |order|
      order.line_items.each do |item|
        deliver(order, item)
      end
    end
  end

  def deliver(order, item)
    notify(item)
  end

  def notify(item)
    item.persisted?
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
export REST_JOB=1 REST_PUBLIC=1 REST_PERSISTED=1
export SAVED_DELIVERY=1
export SAVED_ASSOCIATION=1 REST_SLOTS=1
for checker in scarp steep;do
  for mode in control models;do
    REST_MODELS=$([[ $mode == models ]] && echo 1 || echo 0) bash "$dir/delivery_run.sh" "$root" "$checker" rest_batch "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" control models "$out/audit.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-control/2/sig" "$out/$checker-models/5/sig" >"$out/$checker-pos.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
for checker in scarp steep;do
  REST_MODELS=1 bundle exec ruby -Ilib "$dir/nested_job_test.rb" "$root" "$out/$checker-models/5/report.json"
done
ruby -rjson - "$out/audit.json" <<'RB'
audit = JSON.parse(File.read(ARGV.first))
raise unless audit["shared"].size == 4
audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
RB
