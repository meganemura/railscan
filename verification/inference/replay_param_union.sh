#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
cat >"$app/app/controllers/filter_controller.rb" <<'RB'
class FilterController < ActionController::Base
  def index
    FilterQuery.new(search_params, @user)
  end

  def empty
    FilterQuery.new({results_count: 0}, nil)
  end

  private

  def search_params
    params.permit(:q, :what, :page)
  end
end
RB
cat >"$app/app/services/filter_query.rb" <<'RB'
class FilterQuery
  def initialize(input, user)
    @page = input[:page].to_i
    @page = 1 if @page == 0
    @results_count = input[:results_count] || -1
    @user = user
  end

  def count = @results_count
  def number = @page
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
  for mode in permit union keys;do
    export PARAM_KEYS=0 PARAM_CLOSED=0
    if [[ $mode != permit ]];then PARAM_CLOSED=1;fi
    if [[ $mode == keys ]];then PARAM_KEYS=1;fi
    bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
for mode in permit union keys;do
  ruby "$dir/delivery_audit.rb" "$out" control "$mode" "$out/$mode.json"
done
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-control/0/sig" "$out/$checker-keys/1/sig" >"$out/$checker-pos.json"
  PARAM_CLOSED=1 PARAM_KEYS=1 bundle exec ruby -Ilib "$dir/parameter_union_test.rb" "$root" "$out/$checker-keys/1/report.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
