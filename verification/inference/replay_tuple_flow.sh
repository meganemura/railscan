#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/appcopy"
cp -r "$(realpath "$1/appcopy")" "$app"
cat >"$app/app/services/column_views.rb" <<'RB'
class ColumnViews
  def notes = ContextChain.new.notes.map { |price, note| note }
  def ids = ContextChain.new.customers.map { |price, id| id }
  def prices = ContextChain.new.customers.map { |price, id| price }
  def mixed(flag) = ContextChain.new.either(flag).map { |price, field| field }
  def external(key) = ContextChain.new.unknown(key).map { |price, field| field }
  def changed = ContextChain.new.notes.map { |price, note| note = 0; note }
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
cp -r "$(realpath "$1/bound")" "$out/base"
cp "$app/sig/sigfactory/column_views.rbs" "$out/base/sig/"
for stage in base derived; do
  if [[ "$stage" == derived ]]; then
    bundle exec ruby "$dir/tuple_flow.rb" "$app" "$out/base" "$out/derived"
  fi
  for checker in scarp steep;do
    NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$stage/$checker.json" "$out/$stage/sig"
  done
done
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - "$out" <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
v = ColumnViews.new
raise unless v.notes == []
c = Customer.create!(name:"Ada")
Order.create!(customer:c,total:Money.new(41))
raise unless v.notes == [nil] && v.ids == [c.id] && v.prices == [Money.new(41)]
raise unless v.mixed(true) == v.notes && v.mixed(false) == v.ids
raise unless v.external(:customer_id) == v.ids && v.changed == [0]
out = ARGV.first
changes = JSON.parse(File.read("#{out}/derived/tuple.json")).fetch("changes")
raise unless changes.map { _1["key"].last }.sort == %w[ids mixed notes prices]
%w[scarp steep].each do |checker|
  a,b = %w[base derived].map { JSON.parse(File.read("#{out}/#{_1}/#{checker}.json")).last }
  raise unless a["calls"] == b["calls"] && b["entries"].empty? && a["sources"] == b["sources"]
  gains = a["expressions"].zip(b["expressions"]).each_index.select { |i| a["expressions"][i] != b["expressions"][i] }
  raise unless gains.size == 4 && gains.all? { |i| a["expressions"][i].first == "open" && b["expressions"][i].first == "specified" && a["expressions"][i].drop(2) == b["expressions"][i].drop(2) && a["calls"][i].first.last == "map" }
end
RB
)
bundle exec ruby "$dir/tuple_slice.rb" "$out/derived"
ruby -rjson - "$out/derived/slice.json" <<'RB'
expected = [%w[ids mixed notes prices],%w[ids mixed notes],%w[notes prices],%w[notes]]
raise unless JSON.parse(File.read(ARGV.first)).fetch("states").map { |s| s.fetch("results").map { _1["key"].last }.sort } == expected
RB
