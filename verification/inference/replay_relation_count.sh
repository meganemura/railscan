#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
sed -i '/^    query = Order.group/c\    query = Order.where(status: "paid")\n    query = query.group(:status) if @split' "$app/app/services/filter_query.rb"
sed -i '/^  def invalidate/i\  def simple\n    query = Order.where(status: "paid")\n    query = query.limit(5) if @limit\n    @results_count = query.dup.count\n    @results_count\n  end\n' "$app/app/services/filter_query.rb"
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile,lib} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
bundle exec ruby "$dir/task_scope.rb" "$out/artifact" "$out/overlay"
root="$out/overlay"
export PARAM_CLOSED=1 PARAM_KEYS=1
export PARAM_COUNTS=1
(cd "$app" && COUNT_BOOT="$out/boot.json" RAILS_ENV=development bundle exec ruby bin/rails runner "$dir/count_boot.rb")
for checker in scarp steep;do
  unset COUNT_BOOT
  bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-control" >"$out/$checker-control.log"
  export COUNT_BOOT="$out/boot.json"
  bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-flow" >"$out/$checker-flow.log"
done
ruby "$dir/delivery_audit.rb" "$out" control flow "$out/audit.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-control/1/sig" "$out/$checker-flow/1/sig" >"$out/$checker-pos.json"
  bundle exec ruby -Ilib "$dir/relation_count_test.rb" "$root" "$out/$checker-flow/1/report.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
