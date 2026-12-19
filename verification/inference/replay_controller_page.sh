#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
mkdir -p "$app/app/controllers"
cat >"$app/app/controllers/paging_controller.rb" <<'RB'
class PagingController < ActionController::Base
  before_action :reload_page, only: :offset

  def direct
    @page = params[:page].to_i
    @page = 1 if @page == 0
    @page
  end

  def offset
    limit = 20
    (@page - 1) * limit
  end

  def cached = @page

  def after_reset
    reload_page
    @page
  end

  private

  def reload_page
    @page = params[:page].to_i
    if @page == 0
      @page = 1
    elsif @page < 0
      raise ArgumentError
    end
  end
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
export JOB_CTOR=on
export CTOR_ARRAY=1
export CTOR_CACHE=1
export OPTION_DOMAIN=1 OPTION_COMPARE=1 OPTION_EQUALITY=1
export NUMERIC_FIELDS=1 NUMERIC_NORMAL=1
for checker in scarp steep;do
  for mode in base flow returns;do
    export CONTROLLER_PAGE=1 PAGE_STORAGE=hold
    if [[ $mode == base ]];then CONTROLLER_PAGE=0;fi
    if [[ $mode == flow ]];then PAGE_STORAGE=probe;fi
    bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
for mode in flow returns;do
  ruby "$dir/delivery_audit.rb" "$out" base "$mode" "$out/$mode.json"
done
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-base/5/sig" "$out/$checker-returns/5/sig" >"$out/$checker-pos.json"
  bundle exec ruby -Ilib "$dir/controller_page_test.rb" "$out/overlay" "$out/$checker-returns/5/report.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
(cd "$app" && bundle exec ruby "$dir/controller_runtime.rb")
ruby -rjson - "$out" <<'RB'
audit = JSON.parse(File.read("#{ARGV.first}/returns.json"))
raise unless audit["shared"].size == 4
audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
RB
