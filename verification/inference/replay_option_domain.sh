#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
cat >"$app/app/services/query_options.rb" <<'RB'
class QueryOptions
  attr_reader :category, :sort, :raw
  def initialize(input)
    @raw = input[:raw]
    @category = if %w[products orders].include? input[:category]
      input[:category].to_sym
    else
      :products
    end
    @sort = %w[age price].include?(input[:sort]) ? input[:sort].to_sym : :recent
  end
  def bucket = category
  def ordering = @sort
  def orders? = category == :orders
  def unsafe = raw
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
for checker in scarp steep;do
  for mode in base domain compare equality;do
    export OPTION_DOMAIN=0 OPTION_COMPARE=0 OPTION_EQUALITY=0
    if [[ $mode != base ]];then OPTION_DOMAIN=1;fi
    if [[ $mode == equality ]];then OPTION_EQUALITY=1;fi
    if [[ $mode == compare || $mode == equality ]];then OPTION_COMPARE=1;fi
    bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
for mode in domain compare equality;do
  ruby "$dir/delivery_audit.rb" "$out" base "$mode" "$out/$mode.json"
done
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-base/5/sig" "$out/$checker-equality/5/sig" >"$out/$checker-pos.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
bundle exec ruby -Ilib "$dir/option_domain_test.rb" "$out/overlay"
ruby -rjson - "$out" <<'RB'
{"domain"=>4,"compare"=>6,"equality"=>7}.each do |mode,count|
  audit = JSON.parse(File.read("#{ARGV.first}/#{mode}.json"))
  raise unless audit["shared"].size == count
  audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
end
RB
