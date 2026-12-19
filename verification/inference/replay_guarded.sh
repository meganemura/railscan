#!/usr/bin/env bash
# demand output, tuple output, cache, new directory
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$4"
out=$(realpath "$4")
app="$out/appcopy"
cp -r "$(realpath "$2/appcopy")" "$app"
cat >"$app/app/services/guarded_view.rb" <<'RB'
class GuardedView
  def rows(key)
    case key
    when :note, :customer_id then ContextChain.new.route(1, key)
    else Kernel.raise ArgumentError
    end
  end
  def forwarded(name) = rows(name)
  def labels(key) = forwarded(key).map { |price, label| label }
  def amounts(key) = forwarded(key).map { |price, label| price }
  def open_rows(key)
    case key
    when :note then ContextChain.new.route(1, key)
    else ContextChain.new.route(1, key)
    end
  end
  def implicit(key)
    case key
    when :note then ContextChain.new.route(1, key)
    end
  end
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
cp -r "$1/base" "$out/base"
cp "$app/sig/sigfactory/guarded_view.rbs" "$out/base/sig/"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/base/$checker.json" "$out/base/sig"
done
for mode in 0 1;do
  export GUARDED_CASE=$mode
  export GUARDED_ROW_VIEW=$mode
  bundle exec ruby "$dir/context_graph.rb" "$app" "$out/base" "$3/data0.json" "$3/facts0.json" "$out/graph$mode"
  bundle exec ruby "$dir/demand_flow.rb" "$app" "$out/graph$mode" "$3/data0.json" "$3/facts0.json" "$out/final$mode" demand
done
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker.json" "$out"/{final0,final1}/sig
done
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - "$out" <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
v = GuardedView.new
raise unless v.labels(:note) == []
c = Customer.create!(name:"Ada")
Order.create!(customer:c,total:Money.new(41))
raise unless v.labels(:note) == [nil] && v.labels(:customer_id) == [c.id]
raise unless v.amounts(:note) == v.amounts(:customer_id) && v.amounts(:note) == [Money.new(41)]
[nil,"note",:total].each do |key|
  begin
    v.forwarded(key)
    raise "unexpected normal exit"
  rescue ArgumentError
    raise unless v.implicit(key).nil?
  end
end
raise unless v.open_rows(:total) == [[Money.new(41),Money.new(41)]]
out = ARGV.first
%w[scarp steep].each do |checker|
  a,b = JSON.parse(File.read("#{out}/#{checker}.json"))
  raise unless a["entries"].empty? && b["entries"].empty? && b["lost"].empty? && b["added"].size == 2
  raise unless a["sources"] == b["sources"] && b["added"].all? { _1.last == "map" && _1.first.end_with?("/guarded_view.rb") }
  a["calls"].each_with_index do |call,i|
    raise unless call.first == b["calls"][i].first
    raise if call[1] == "typed" && call != b["calls"][i]
    raise if a["expressions"][i].first == "specified" && a["expressions"][i] != b["expressions"][i]
  end
end
RB
)
# Missing id reader leaves the price projection intact but no labels.
bundle exec ruby "$dir/demand_flow.rb" "$app" "$out/base" "$3/data0.json" "$3/facts2.json" "$out/partial" demand
ruby -rjson - "$out" <<'RB'
out = ARGV.first
expected = {"final0"=>[], "final1"=>%w[amounts labels], "partial"=>%w[amounts]}
expected.each do |stage,names|
  report = JSON.parse(File.read("#{out}/#{stage}/demand.json"))
  raise unless report.fetch("changes").select { _1["key"].first == "::GuardedView" }.map { _1["key"].last }.sort == names
end
graph = JSON.parse(File.read("#{out}/graph1/graph.json"))
raise unless graph["changes"].map { JSON.parse(_1["id"]).first }.select { _1.first == "::GuardedView" }.map(&:last).sort == %w[forwarded rows]
RB
