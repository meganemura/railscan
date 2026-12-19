#!/usr/bin/env bash
# replay_mutable output including wide boundary, new directory
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/appcopy"
cp -r "$(realpath "$1/appcopy")" "$app"
cat >"$app/app/services/branch_view.rb" <<'RB'
class BranchView
  def nullable = ContextChain.new.notes.map { |price, note| note = "ok" if note; note }
  def prices = ContextChain.new.notes.map { |price, note| price = 0 if note; price }
  def split(flag) = ContextChain.new.either(flag).map { |price, field| field = 1 unless field; field }
  def aliasing = ContextChain.new.notes.map { |price, note| note = price; price = 1; note }
  def overwritten = ContextChain.new.notes.map { |price, note| if note; price = "x"; else; price = 1; end; price }
  def external(key) = ContextChain.new.unknown(key).map { |price, field| field = "x" if field; field }
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir "$out/base"
cp -r "$1/wide"/{sig,contexts.json} "$out/base/"
cp "$app/sig/sigfactory/branch_view.rbs" "$out/base/sig/"
for checker in scarp steep;do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/base/$checker.json" "$out/base/sig"
done
for mode in 0 1;do
  TUPLE_INPUTS=$mode bundle exec ruby "$dir/block_writes.rb" "$app" "$out/base" "$out/run$mode"
done
for checker in scarp steep;do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker.json" "$out"/{run0,run1}/sig
done
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
v = BranchView.new
raise unless v.split(true) == []
c = Customer.create!(name:"Ada")
o = Order.create!(customer:c,total:Money.new(41))
raise unless v.nullable == [nil] && v.prices == [Money.new(41)] && v.aliasing == [Money.new(41)]
raise unless v.split(true) == [1] && v.split(false) == [c.id] && v.overwritten == [1]
o.update!(note:"text")
raise unless v.nullable == ["ok"] && v.prices == [0] && v.split(true) == ["text"] && v.overwritten == ["x"]
raise unless v.aliasing == [Money.new(41)]
RB
)
ruby -rjson - "$out" <<'RB'
root = ARGV.first
%w[scarp steep].each do |checker|
  a,b = JSON.parse(File.read("#{root}/#{checker}.json"))
  raise unless a["entries"].size == 2 && a.values_at("entries","calls","sources") == b.values_at("entries","calls","sources")
  delta = a["expressions"].zip(b["expressions"]).each_with_index.filter_map do |(x,y),i|
    next if x == y
    call = a["calls"][i].first
    raise unless x.first == "open" && y.first == "specified" && call.last == "map" && call.first.end_with?("/branch_view.rb")
    call[1]["line"]
  end
  raise unless delta.sort == [2,3,4,5]
end
RB
