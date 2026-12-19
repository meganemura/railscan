#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
cat >"$app/app/controllers/palette_controller.rb" <<'RB'
class PaletteController < ActionController::Base
  def choose
    hex = params[:hex]
    @background = "##{hex}0000"
    [[6, :blue, "#0000#{hex}"], [2, :yellow, "none"]].each do |limit, name, color|
      break unless rand(limit) == 0
      @logo = name
      @background = color
      @odds = limit
    end
  end

  def background = @background
  def logo = @logo
  def odds = @odds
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
export CONTROLLER_PAGE=1
for checker in scarp steep;do
  bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-base" >"$out/$checker-base.log"
  TUPLE_COLUMNS=1  bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-columns" >"$out/$checker-columns.log"
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-base/5/sig" "$out/$checker-columns/5/sig" >"$out/$checker-pos.json"
done
ruby "$dir/delivery_audit.rb" "$out" base columns "$out/audit.json"
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
