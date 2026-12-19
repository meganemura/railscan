#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
app=$(realpath "$1/appcopy")
mkdir "$3"
out=$(realpath "$3")
export GUARDED_CASE=1 GUARDED_ROW_VIEW=1 CASE_NIL=1
bundle exec ruby "$dir/context_graph.rb" "$app" "$1/base" "$2/data0.json" "$2/facts0.json" "$out/graph"
bundle exec ruby "$dir/demand_flow.rb" "$app" "$out/graph" "$2/data0.json" "$2/facts0.json" "$out/final" demand
for checker in scarp steep;do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker.json" "$out/final/sig"
done
ruby -rjson - "$1" "$out" <<'RB'
before,after = ARGV
%w[scarp steep].each do |checker|
  a,b = [before,after].map { JSON.parse(File.read("#{_1}/#{checker}.json")).last }
  raise unless b["entries"].empty? && a.values_at("calls","expressions","sources") == b.values_at("calls","expressions","sources")
end
graph = JSON.parse(File.read("#{after}/graph/graph.json"))
change = graph["changes"].find { JSON.parse(_1["id"]).first.last == "implicit" }
raise unless graph["nodes"].fetch(change.fetch("id")).fetch("answer").sort == ["::Array[[::Money, (::String)?]]","nil"]
raise if graph["changes"].any? { JSON.parse(_1["id"]).first.last == "open_rows" }
RB
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
v = GuardedView.new
raise unless v.implicit(:note) == [] && v.implicit(:customer_id).nil?
c = Customer.create!(name:"Ada")
Order.create!(customer:c,total:Money.new(41))
raise unless v.implicit(:note) == [[Money.new(41),nil]] && v.implicit(nil).nil?
RB
)
