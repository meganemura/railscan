#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
root=$(head -1 "$1/setup.log")
storage=$(realpath "$3/wrapped/storage.json")
mkdir "$4"
out=$(realpath "$4")
app="$out/appcopy"
mkdir "$app"
cp -a "$root"/{Gemfile,Gemfile.lock,Rakefile,Steepfile,app,bin,config,db,test,vendor} "$app/"
mkdir -p "$app/app/services"
cat >"$app/app/services/storage_export.rb" <<'RB'
class StorageExport
  def amount = Order.new(total: Money.new(41)).total_before_type_cast
  def cents = Order.new(total: 41).total_before_type_cast
  def digits = Order.new(customer_id: "41").customer_id_before_type_cast
  def key = Order.new(customer_id: Customer::Id[41]).customer_id_before_type_cast
  def placed = Order.new(placed_at: Time.now).placed_at_for_database
  def expiry = Coupon.new(expires_on: Date.today).expires_on_for_database
  def missing = Order.new(placed_at: nil).placed_at_for_database
  def unknown(value) = Order.new(total: value).total_before_type_cast
  def changed = Order.new(total: 41) { |order| order.total = Money.new(42) }.total_before_type_cast
  def different = Order.new(total: 41).customer_id_before_type_cast
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
diff -qr -x storage_export.rbs "$root/sig/sigfactory" "$app/sig/sigfactory"
bundle exec ruby "$dir/product_flow.rb" "$app" "$2" "$out/base"
cp "$app/sig/sigfactory/storage_export.rbs" "$out/base/sig/"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/base/$checker.json" "$out/base/sig"
done
WRITER=0 bundle exec ruby "$dir/fresh_storage.rb" "$app" "$out/base" "$storage" "$out/simple"
WRITER=1 bundle exec ruby "$dir/fresh_storage.rb" "$app" "$out/base" "$storage" "$out/effect"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker.json" "$out"/{simple,effect}/sig
done
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - "$out" <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
%w[scarp steep].each do |checker|
  before = JSON.parse(File.read("#{ARGV.first}/base/#{checker}.json")).first
  JSON.parse(File.read("#{ARGV.first}/#{checker}.json")).each do |stage|
    raise unless %w[calls entries expressions].all? { stage.fetch(_1) == before.fetch(_1) }
  end
end
subject = StorageExport.new
%w[simple effect].zip([7,8]).each do |name,count|
  proof = JSON.parse(File.read("#{ARGV.first}/#{name}/fresh.json")).fetch("proof")
  types = proof.select { _1["output"] }
  raise unless types.size == count
  types.each do |entry|
    value = subject.public_send(entry["key"].last)
    type = entry["output"]
    raise unless type == "nil" ? value.nil? : Object.const_get(type) === value
  end
end
x = Object.new
raise unless subject.unknown(x).equal?(x) && subject.changed.is_a?(Money) && subject.different.nil?
RB
)
