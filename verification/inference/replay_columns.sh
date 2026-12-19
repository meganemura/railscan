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
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
diff -qr -x column_export.rbs "$root/sig/sigfactory" "$app/sig/sigfactory"
bundle exec ruby "$dir/product_flow.rb" "$app" "$2" "$out/base"
cp "$app/sig/sigfactory/column_export.rbs" "$out/base/sig/"
for stage in base naive guarded final; do
  case "$stage" in
    naive|guarded)
      naive=0
      if [[ $stage == naive ]]; then naive=1; fi
      NAIVE=$naive bundle exec ruby "$dir/column_shapes.rb" "$app" "$out/base" "$1/local/attributes.json" "$out/$stage";;
    final) bundle exec ruby "$dir/column_blocks.rb" "$app" "$out/guarded" "$out/final";;
  esac
  for checker in scarp steep; do
    NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$stage/$checker.json" "$out/$stage/sig"
  done
done
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - "$out" <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
x = ColumnExport.new
raise unless x.item.nil? && x.pairs.empty?
customer = Customer.create!(name:"Ada")
order = Order.create!(customer:,total:Money.new(42))
order.line_items.create!(sku:"first",unit_price:Money.new(4))
raise unless x.pairs == [[customer.id,Money.new(42)]] && x.duplicate == [[order.id,order.id]]
raise unless x.triples == [[Money.new(42),nil,order.id]] && x.item == [order.id,Money.new(4)]
raise unless x.totals == [42] && x.ids == [customer.id.value] && x.first == 42 && x.dynamic(:note) == [[Money.new(42),nil]]
%w[scarp steep].each do |checker|
  base,naive,guarded,final = %w[base naive guarded final].map { JSON.parse(File.read("#{ARGV.first}/#{_1}/#{checker}.json")).first }
  dynamic = [naive,guarded,final].map do |stage|
    raise unless stage["entries"].empty? && (base["calls"].select { _1[1] == "typed" } - stage["calls"]).empty?
    raise unless base["calls"].map(&:first).tally == stage["calls"].map(&:first).tally
    found = stage["calls"].zip(stage["expressions"]).select { |c,e| c.first.first.end_with?("/column_export.rb") && c.first[1]["line"] == 10 && c.first.last == "pluck" }
    raise unless found.one?
    found.first.last[1]
  end
  raise unless dynamic.first.include?("Customer::Id") && dynamic.drop(1).all? { _1.include?("untyped") }
end
RB
)
