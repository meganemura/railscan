#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
root=$(head -1 "$1/setup.log")
mkdir "$3"
out=$(realpath "$3")
app="$out/appcopy"
mkdir "$app"
cp -a "$root"/{Gemfile,Gemfile.lock,Rakefile,Steepfile,app,bin,config,db,test,vendor} "$app/"
mkdir -p "$app/app/services"
cat >"$app/app/services/column_export.rb" <<'RB'
class ColumnExport
  def pairs = Order.all.pluck(:customer_id, :total)
  def reverse = Order.all.pluck(:total, :customer_id)
  def triples = Order.all.pluck(:total, :note, :id)
  def duplicate = Order.all.pluck(:id, :id)
  def item = LineItem.all.pick(:order_id, :unit_price)
  def totals = pairs.map { |customer_id, total| total.cents }
  def ids = pairs.map { |customer_id, total| customer_id.value }
  def first = reverse.first&.first&.cents
  def dynamic(column) = Order.all.pluck(:total, column)
  def nested(field)
    rows = Order.all
    rows.pluck(:customer_id, field).size
  end
  def coupon_keys(field)
    records = Coupon.all
    records.pluck(:id, field).size
  end
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
diff -qr -x column_export.rbs "$root/sig/sigfactory" "$app/sig/sigfactory"
bundle exec ruby "$dir/product_flow.rb" "$app" "$2" "$out/base"
cp "$app/sig/sigfactory/column_export.rbs" "$out/base/sig/"
export NAIVE=0 DIRECT_ONLY=0
bundle exec ruby "$dir/column_shapes.rb" "$app" "$out/base" "$1/local/attributes.json" "$out/guard"
bundle exec ruby "$dir/relation_receivers.rb" "$app" "$out/guard" "$out/bound"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker.json" "$out"/{base,bound}/sig
done
bundle exec ruby "$dir/column_shapes.rb" "$app" "$out/base" "$1/local/attributes.json" "$out/refined" "$out"/{scarp,steep}.json
bundle exec ruby "$dir/relation_receivers.rb" "$app" "$out/refined" "$out/specialized"
bundle exec ruby "$dir/column_outer.rb" "$app" "$out/specialized" "$out/final" "$out"/{scarp,steep}.json
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/final/$checker.json" "$out/final/sig"
done
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - "$out" <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
x = ColumnExport.new
raise unless x.coupon_keys(:code) == 0
Coupon.create!(code:"code",percent:2)
raise unless x.coupon_keys(:code) == 1
c = Customer.create!(name:"Ada")
o = Order.create!(customer:c,total:Money.new(42))
raise unless x.duplicate == [[o.id,o.id]] && x.nested(:note) == 1
%w[scarp steep].each do |checker|
  base,bound = JSON.parse(File.read("#{ARGV.first}/#{checker}.json"))
  final = JSON.parse(File.read("#{ARGV.first}/final/#{checker}.json")).first
  raise unless final["entries"].empty? && final["calls"] == bound["calls"] && (base["calls"].select { _1[1]=="typed" } - final["calls"]).empty?
  columns = final["calls"].zip(final["expressions"]).filter_map do |c,e|
    [c.first[1]["line"],e[1]] if c.first.first.end_with?("/column_export.rb") && c.first.last == "pluck"
  end.to_h
  raise unless columns.fetch(5).include?("Order::Id") && [10,13,17].all? { columns.fetch(_1).include?("untyped") }
end
RB
)
