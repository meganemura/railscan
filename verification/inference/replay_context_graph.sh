#!/usr/bin/env bash
# replay_contexts output, sites, peer, output
set -eu
dir=$(dirname "$(realpath "$0")")
root=$(realpath "$1/appcopy")
mkdir "$4"
out=$(realpath "$4")
app="$out/appcopy"
mkdir "$app"
cp -a "$root"/{Gemfile,Gemfile.lock,Rakefile,Steepfile,app,bin,config,db,test,vendor} "$app/"
cat >"$app/app/services/context_chain.rb" <<'RB'
class ContextChain
  def select_column(key, depth)
    depth.zero? ? ColumnExport.new.dynamic(key) : route(depth - 1, key)
  end

  def route(n, field) = select_column(field, n)
  def notes = route(3, :note)
  def customers = select_column(:customer_id, 2)
  def unknown(field) = route(1, field)
  def uncertain(flag) = flag ? notes : unknown(flag)
  def either(flag) = flag ? notes : customers
  def via_updates(v) = forward_updates(v, nil)
  def forward_updates(patch, other) = WideExport.new.dynamic(other, patch)
  def stable = via_updates({field_1: "done"})
  def absent = via_updates({field_2: 1})
  def open_updates(x) = via_updates(x)
  def stalled(key) = stalled(key)
  def ungrounded = stalled(:note)
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
diff -qr -x context_chain.rbs "$root/sig/sigfactory" "$app/sig/sigfactory"
cp -r "$1/round/1" "$out/base"
cp "$app/sig/sigfactory/context_chain.rbs" "$out/base/sig/"
attrs="$3/local/attributes.json"
ruby -rjson -e 'a=JSON.parse(File.read(ARGV.first));puts JSON.generate(a.reject { _1.values_at("model","column") == %w[Order customer_id] })' "$attrs" >"$out/drop.json"
for stage in base bound drop; do
  if [[ "$stage" != base ]]; then
    if [[ "$stage" == drop ]]; then attrs="$out/drop.json"; fi
    bundle exec ruby "$dir/context_graph.rb" "$app" "$out/base" "$2/input/data.json" "$attrs" "$out/$stage"
  fi
  for checker in scarp steep; do
    NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$stage/$checker.json" "$out/$stage/sig"
  done
done
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - "$out" <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
c = Customer.create!(name:"Ada")
Order.create!(customer:c,total:Money.new(41))
s = ContextChain.new
raise unless s.stable == "done" && s.absent == 1 && s.notes == [[Money.new(41),nil]]
raise unless s.customers == [[Money.new(41),c.id]] && s.either(true) == s.notes && s.either(false) == s.customers
raise unless s.unknown(:note) == s.notes && s.unknown(:customer_id) == s.customers
raise unless s.open_updates({field_1:false}) == false
%w[scarp steep].each do |checker|
  base,*variants = %w[base bound drop].map { JSON.parse(File.read("#{ARGV.first}/#{_1}/#{checker}.json")).first }
  variants.each { |v| raise unless v["entries"].empty? && v["calls"] == base["calls"] }
end
%w[bound drop].zip([%w[absent customers either notes stable],%w[absent notes stable]]).each do |stage,names|
  graph = JSON.parse(File.read("#{ARGV.first}/#{stage}/graph.json"))
  raise unless graph["changes"].map { JSON.parse(_1["id"]).first.last }.sort == names
  raise unless graph["nodes"].values.any? { _1["reason"] == "no productive exit" }
end
RB
)
