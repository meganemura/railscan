#!/usr/bin/env bash
# replay_mutable output; diagnostic experiment, never install this variant.
set -eu
dir=$(dirname "$(realpath "$0")")
out=$(realpath "$1")
app="$out/appcopy"
mkdir "$out/wide"
cp -r "$out/two"/{sig,contexts.json} "$out/wide/"
sed -i 's/^  def total: () -> ::Money$/  def total: () -> ::Money?/' "$out/wide/sig/order.rbs"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/wide/$checker.json" "$out/wide/sig"
done
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - "$out" <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
require_relative "test/support/receipt_printer"
c = Customer.create!(name:"Ada")
o = Order.create!(customer:c,total:Money.new(41))
printer = ReceiptPrinter.new
raise unless String === o.summary && printer.lines(o) == ["41"]
o.total = nil
[-> { o.summary }, -> { printer.lines(o) }].each do |run|
  begin
    run.call
    raise "missing exception"
  rescue NoMethodError => error
    raise unless error.name == :cents && error.receiver.nil?
  end
end
%w[scarp steep].each do |checker|
  before,after = %w[two wide].map { JSON.parse(File.read("#{ARGV.first}/#{_1}/#{checker}.json")).last }
  raise unless before["sources"] == after["sources"] && after["entries"].size == 2
  raise unless after["entries"].all? { _1.include?("does not have method `cents`") }
  raise unless before["calls"].map(&:first) == after["calls"].map(&:first)
  changes = before["calls"].zip(after["calls"]).reject { |a,b| a == b }
  p changes.map { |a,b| [a.first.first,a.first[1],a.first.last,a.last,b[1],b.last] }
end
RB
)
