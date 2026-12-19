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
cat >"$app/app/services/address_export.rb" <<'RB'
class AddressExport
  def street = Address.new("Oak", 2).street.upcase
  def city = Address[2, "Oslo"].city.upcase
  def number = Address.new(city: Money.new(7), street: "Oak").city.cents
  def customer = Address[street: Customer::Id[1], city: "Oslo"].street.value
  def alternate = Address.new(false, Money.new(9)).city
  def opaque(value) = Address.new(value, "Oslo").street
  def other(value) = Address.new(value, "Oslo").city.upcase
  def changed = Address.new("Oak", 2).with(street: Money.new(7)).street.cents
  def preserved = Address.new("Oak", 2).with(city: Money.new(3)).street.upcase
  def both = Address.new(1, 2).with(city: "Oslo", street: 0).city.upcase
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
diff -qr -x address_export.rbs "$root/sig/sigfactory" "$app/sig/sigfactory"
bundle exec ruby "$dir/product_flow.rb" "$app" "$2" "$out/base"
cp "$app/sig/sigfactory/address_export.rbs" "$out/base/sig/"
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment "$dir/data_parameters.rb" "$out/base" "$out/poly")
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker.json" "$out"/{base,poly}/sig
done
bundle exec ruby "$dir/data_consumers.rb" "$app" "$out/poly" "$out/result" "$out"/{scarp,steep}.json
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker-final.json" "$out/result/sig"
done
# Never pass the synthetic Data#with specialization into the target graph.
cp -r "$out/base" "$out/projected"
cp "$out/result/sig/address_export.rbs" "$out/projected/sig/"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker-projected.json" "$out/projected/sig"
done
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - "$out" <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
s = AddressExport.new
x = Object.new
raise unless s.opaque(x).equal?(x) && s.other(x) == "OSLO"
raise unless [s.street,s.city,s.number,s.customer,s.alternate.cents,s.changed,s.preserved,s.both] == ["OAK","OSLO",7,1,9,7,"OAK","OSLO"]
%w[scarp steep].each do |checker|
  base,poly = JSON.parse(File.read("#{ARGV.first}/#{checker}.json"))
  final = JSON.parse(File.read("#{ARGV.first}/#{checker}-final.json")).first
  raise unless final["entries"].empty? && poly["calls"] == final["calls"]
  drift = base["calls"].select { _1[1] == "typed" } - final["calls"]
  raise unless drift.size == 3 && drift.all? { _1.last == ["::Data#with"] }
  File.write("#{ARGV.first}/#{checker}-rejected.json",JSON.pretty_generate({drift:,accepted:false}))
  projected = JSON.parse(File.read("#{ARGV.first}/#{checker}-projected.json")).first
  raise unless projected["entries"].empty? && base["calls"] == projected["calls"]
  raise unless base["expressions"].map { _1.take(3) } == projected["expressions"].map { _1.take(3) }
end
RB
)
