#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
cat >"$app/app/helpers/holiday_helper.rb" <<'RB'
module HolidayHelper
  def self.logo
    time = Time.current
    if time.month == 3
      :spring
    elsif time.month == 12
      :winter
    end
  end
end
RB
sed -i '/^  def choose/a\    return if (@logo = HolidayHelper.logo)' "$app/app/controllers/palette_controller.rb"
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
export TUPLE_COLUMNS=1 COLUMN_READ=1
for checker in scarp steep;do
  bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-base" >"$out/$checker-base.log"
  COLUMN_HELPERS=1 bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-helpers" >"$out/$checker-helpers.log"
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-base/5/sig" "$out/$checker-helpers/5/sig" >"$out/$checker-pos.json"
done
ruby "$dir/delivery_audit.rb" "$out" base helpers "$out/audit.json"
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
ruby -rjson - "$out/audit.json" <<'RB'
audit = JSON.parse(File.read(ARGV.first))
raise unless audit["shared"].size == 1
audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
RB
for checker in scarp steep;do
  COLUMN_HELPERS=1 bundle exec ruby -Ilib "$dir/tuple_helper_test.rb" "$out/overlay" "$out/$checker-helpers/5/report.json"
done
