#!/usr/bin/env bash
# job_inventory_fixture.sh output and a new directory.
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
mkdir "$app"
root=$(realpath "$1/scarp")
cp -a "$root"/{Gemfile,Gemfile.lock,Rakefile,Steepfile,app,bin,config,db,test,vendor} "$app/"
cat >"$app/app/jobs/dispatch_job.rb" <<'RB'
class DispatchJob < ActiveJob::Base
  def perform(purchase)
    @purchase = purchase
    ShippingJob.perform_later(purchase.line_items.first!)
    summary
  end
  def current = @purchase
  def summary = current&.summary
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
for checker in scarp steep;do
  for mode in args state open;do
    bash "$dir/delivery_run.sh" "$out/artifact" "$checker" "$mode" "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_compare.rb" "$out" scarp steep
ruby -rjson - "$out" <<'RB'
root = ARGV.first
report = JSON.parse(File.read("#{root}/comparison.json"))
raise unless report.fetch("consensus").size == 11
report.fetch("comparisons").each_value do |variants|
  variants.each_value { |v| raise unless v.except("gained").values.all?(&:empty?) }
  raise unless variants["control"]["gained"].size == 1
end
%w[scarp steep].each do |checker|
  open = JSON.parse(File.read("#{root}/#{checker}-open/1/report.json"))
  raise unless open["state"].all? { |k,_| k[1] == "return" && %w[::PingJob ::PairJob].include?(k.first) }
end
RB
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
ShippingJob.queue_adapter = :test
raise unless ActiveJob::QueueAdapters::TestAdapter === ShippingJob.queue_adapter
job = DispatchJob.new
raise unless job.current.nil? && job.summary.nil?
c = Customer.create!(name:"Ada")
o = Order.create!(customer:c,total:Money.new(41))
LineItem.create!(order:o,sku:"x",unit_price:Money.new(41))
raise unless job.perform(o) == o.summary && job.current.equal?(o)
o.total = nil
begin
  job.summary
  raise "lost exceptional exit"
rescue NoMethodError => e
  raise unless e.name == :cents && e.receiver.nil?
end
RB
)
