#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
sed -i '/^  def count/i\  def grouped\n    query = Order.group(:status)\n    @results_count = query.dup.count\n    @results_count = @results_count.count if @results_count.is_a? Hash\n    @results_count\n  end\n\n  def invalidate\n    @results_count = 0\n  end\n' "$app/app/services/filter_query.rb"
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile,lib} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
bundle exec ruby "$dir/task_scope.rb" "$out/artifact" "$out/overlay"
root="$out/overlay"
export PARAM_CLOSED=1 PARAM_KEYS=1
for checker in scarp steep;do
  for mode in control exit local;do
    export PARAM_CLOSED=1 PARAM_COUNTS=1
    if [[ $mode == control ]];then PARAM_COUNTS=0;fi
    if [[ $mode == local ]];then PARAM_CLOSED=0;fi
    bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" control exit "$out/audit.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-control/1/sig" "$out/$checker-exit/1/sig" >"$out/$checker-pos.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
for checker in scarp steep;do
  PARAM_CLOSED=1 PARAM_COUNTS=1 bundle exec ruby -Ilib "$dir/normalized_count_test.rb" "$root" "$out/$checker-exit/1/report.json"
done
