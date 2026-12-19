#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
sed -i '/^  attr_reader/a\  attr_reader :page
/^  def initialize(input)/a\    @page = input[:page].to_i\n    @page = 1 if @page == 0
/^  def unsafe/i\  def number = @page\n  def per_page = 20\n  def offset = (page - 1) * per_page\n  def following = page + 1' "$app/app/services/query_options.rb"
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
for checker in scarp steep;do
  for mode in base fields normal;do
    export NUMERIC_FIELDS=0 NUMERIC_NORMAL=0
    if [[ $mode != base ]];then NUMERIC_FIELDS=1;fi
    if [[ $mode == normal ]];then NUMERIC_NORMAL=1;fi
    bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
for mode in fields normal;do
  ruby "$dir/delivery_audit.rb" "$out" base "$mode" "$out/$mode.json"
done
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-base/5/sig" "$out/$checker-normal/5/sig" >"$out/$checker-pos.json"
  bundle exec ruby -Ilib "$dir/numeric_fields_test.rb" "$out/overlay" "$out/$checker-normal/5/report.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
ruby -rjson - "$out" <<'RB'
{"fields"=>2,"normal"=>4}.each do |mode,n|
  audit = JSON.parse(File.read("#{ARGV.first}/#{mode}.json"))
  raise unless audit["shared"].size == n
  audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
end
RB
