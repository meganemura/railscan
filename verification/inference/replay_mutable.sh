#!/usr/bin/env bash
# guarded, case_nil, cache, output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$4"
out=$(realpath "$4")
app="$out/appcopy"
cp -r "$(realpath "$1/appcopy")" "$app"
cat >"$app/app/services/charge_readout.rb" <<'RB'
class ChargeReadout
  def from_input(order) = Payments::CardCharge.new(order).amount
  def cents(order) = from_input(order)&.cents
  def required(order) = from_input(order).cents
  def missing = Payments::CardCharge.new(Order.new(total: nil)).amount
  def fresh = Payments::CardCharge.new(Order.new(total: 41)).amount
  def forward = missing
  def guarded = forward&.cents
  def database = Order.all.pluck(:total, :note)
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
cp -r "$2/final" "$out/base"
cp "$app/sig/sigfactory/charge_readout.rbs" "$out/base/sig/"
for checker in scarp steep;do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/base/$checker.json" "$out/base/sig"
done
for stage in one two;do
  if [[ "$stage" == one ]]; then export TRY_TUPLES=1;else unset TRY_TUPLES;fi
  bundle exec ruby "$dir/mutable_reads.rb" "$app" "$out/base" "$3/facts0.json" "$out/$stage"
  for checker in scarp steep;do
    NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$stage/$checker.json" "$out/$stage/sig"
  done
done
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - "$out" <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
v = ChargeReadout.new
raise unless v.missing.nil? && v.forward.nil? && v.guarded.nil? && v.fresh == Money.new(41)
o = Order.new(total:nil)
raise unless v.cents(o).nil? && v.from_input(o).nil?
begin
  v.required(o)
  raise "no nil failure"
rescue NoMethodError => error
  raise unless error.name == :cents && error.receiver.nil?
end
c = Customer.create!(name:"Ada")
o = Order.create!(customer:c,total:Money.new(41))
charge = Payments::CardCharge.new(o)
raise unless charge.amount == Money.new(41)
o.total = nil
raise unless o.persisted? && charge.amount.nil? && v.database == [[Money.new(41),nil]]
raise unless charge.amount.nil? && o.reload.total == Money.new(41) && charge.amount == Money.new(41)
%w[scarp steep].each do |checker|
  base,attempt,after = %w[base one two].map { JSON.parse(File.read("#{ARGV.first}/#{_1}/#{checker}.json")).last }
  raise unless attempt["entries"].size == 2 && attempt["entries"].all? { _1.include?("::Array[::Array[untyped]]") }
  raise unless base["sources"] == after["sources"] && after["entries"].empty? && base["entries"].empty?
  raise unless base["calls"].size == after["calls"].size
  changes = []
  base["calls"].each_with_index do |call,i|
    new_call = after["calls"][i]
    raise unless call.first == new_call.first
    raise unless call == new_call || (call[1] == "untyped" && new_call.last == ["::Money#cents"])
    next if base["expressions"][i] == after["expressions"][i]
    raise unless call.first.first == "app/services/charge_readout.rb"
    changes << [call.first[1]["line"],call.first.last]
  end
  raise unless changes.sort == [[2,"amount"],[5,"amount"],[6,"amount"],[7,"missing"],[8,"cents"],[8,"forward"]]
end
RB
)
