#!/usr/bin/env bash
# replay_mutable_boundary output, new output
set -eu
dir=$(dirname "$(realpath "$0")")
app=$(realpath "$1/appcopy")
mkdir "$2"
out=$(realpath "$2")
bundle exec ruby "$dir/normal_chain.rb" "$app" "$1/wide" "$out/proof.json" "$out/candidate"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker.json" "$out/candidate/sig"
done
ruby -rjson - "$1" "$out" <<'RB'
root,out = ARGV
%w[scarp steep].each do |checker|
  a,b = ["#{root}/wide",out].map { JSON.parse(File.read("#{_1}/#{checker}.json")).last }
  raise unless a["entries"].size == 2 && a.values_at("entries","sources","calls","expressions") == b.values_at("entries","sources","calls","expressions")
end
proof = JSON.parse(File.read("#{out}/proof.json"))
raise unless proof["normal"].map { _1["type"] }.sort == %w[::Integer ::Integer ::String]
raise unless proof["joins"].map { _1["type"] } == ["::Array[::String]"]
RB
# Local dependency removal only. Do not treat the old reports as a new audit.
cp -r "$1/wide" "$out/withdrawn"
sed -i '/^  def cents:/d' "$out/withdrawn/sig/money.rbs"
bundle exec ruby "$dir/normal_chain.rb" "$app" "$out/withdrawn" "$out/withdrawn.json"
ruby -rjson -e 'raise unless JSON.parse(File.read(ARGV.first)).values_at("normal","joins") == [[],[]]' "$out/withdrawn.json"
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
require_relative "test/support/receipt_printer"
customer = Customer.create!(name:"Ada")
order = Order.create!(customer:,total:Money.new(41))
item = LineItem.create!(order:,sku:" x ",unit_price:Money.new(41))
raise unless ReceiptPrinter.new.lines(order) == ["X","41"]
order.total = nil
begin
  ReceiptPrinter.new.lines(order)
  raise "unexpected normal exit"
rescue NoMethodError => error
  raise unless error.name == :cents && error.receiver.nil?
end
RB
)
