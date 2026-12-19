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
    @record = Coupon.new
    if @record.save
      BatchJob.perform_later(@record)
    end
  end

  def reset
    @record = nil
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
for checker in scarp steep;do
  for mode in control saved;do
    SAVED_DELIVERY=$([[ $mode == saved ]] && echo 1 || echo 0) bash "$dir/delivery_run.sh" "$root" "$checker" rest_batch "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" control saved "$out/audit.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-control/0/sig" "$out/$checker-saved/5/sig" >"$out/$checker-pos.json"
  bundle exec ruby -Ilib "$dir/saved_delivery_test.rb" "$root" "$out/$checker-saved/5/report.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
ruby -rjson - "$out/audit.json" <<'RB'
audit = JSON.parse(File.read(ARGV.first))
raise unless audit["shared"].size == 6
audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
RB
