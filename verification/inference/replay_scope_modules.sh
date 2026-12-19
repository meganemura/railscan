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
cat >"$app/app/services/scope_export.rb" <<'RB'
class ScopeExport
  def orders = Order.all
  def raw = Order.unscoped
  def latest = Order.unscoped.first!
  def label = Customer.unscoped.first!.name.upcase
  def address = Customer.unscoped { Customer.first!.email }
  def token = Order.unscoped { "ready" }
  def interleaved = Customer.unscoped { Order.unscoped { LineItem.first!.sku } }
  def subclass = GiftCoupon.all.first!
  def other = Coupon.all.first!
  def external(value) = Order.unscoped { value }
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
diff -qr -x scope_export.rbs "$root/sig/sigfactory" "$app/sig/sigfactory"
bundle exec ruby "$dir/product_flow.rb" "$app" "$2" "$out/base"
cp "$app/sig/sigfactory/scope_export.rbs" "$out/base/sig/"
bundle exec ruby "$dir/scope_modules.rb" "$app" "$out/base" "$out/bound"
bundle exec ruby "$dir/scope_modules.rb" "$root" "$2/operation" "$out/original"
for checker in scarp steep; do
  export NOTED=1 SIGFACTORY_CHECKER=$checker
  bundle exec ruby -Ilib "$dir/flow_audit.rb" "$root" "$out/original/$checker.json" "$out/original/sig"
  bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker.json" "$out"/{base,bound}/sig
done
bundle exec ruby "$dir/scope_results.rb" "$app" "$out/bound" "$out/final" "$out"/{scarp,steep}.json
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/final/$checker.json" "$out/final/sig"
done
input=$(realpath "$2")
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - "$out" "$input" <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
s = ScopeExport.new
c = Customer.create!(name:"Ada")
o = Order.create!(customer:c,total:Money.new(42))
o.line_items.create!(sku:"first",unit_price:Money.new(4))
Coupon.create!(code:"code",percent:2)
GiftCoupon.create!(code:"gift",percent:3)
x = Object.new
raise unless s.orders.klass == Order && s.raw.klass == Order && s.latest == o
raise unless s.label == "ADA" && s.address.nil? && s.token == "ready" && s.interleaved == "FIRST"
raise unless s.subclass.instance_of?(GiftCoupon) && s.other.is_a?(Coupon) && s.external(x).equal?(x)
%w[scarp steep].each do |checker|
  orig = JSON.parse(File.read("#{ARGV[1]}/#{checker}.json")).last
  check = JSON.parse(File.read("#{ARGV.first}/original/#{checker}.json")).first
  raise unless %w[calls expressions entries].all? { orig[_1] == check[_1] }
  base,bound = JSON.parse(File.read("#{ARGV.first}/#{checker}.json"))
  final = JSON.parse(File.read("#{ARGV.first}/final/#{checker}.json")).first
  raise unless final["entries"].empty? && final["calls"] == bound["calls"] && (base["calls"].select { _1[1]=="typed" } - final["calls"]).empty?
end
RB
)
