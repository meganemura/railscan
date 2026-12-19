#!/usr/bin/env bash
# replay_delivery_state output, fresh directory
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
cat >"$app/app/jobs/order_based_job.rb" <<'RB'
class OrderBasedJob < ActiveJob::Base
  around_perform do |work, run|
    arg = work.arguments[0]
    record = if arg.is_a?(Integer)
      Order.find(arg)
    else
      arg
    end
    work.arguments[0] = record
    run.call
  end
end
RB
sed -i 's/DispatchJob < ActiveJob::Base/DispatchJob < OrderBasedJob/' "$app/app/jobs/dispatch_job.rb"
sed -i '/PingJob.perform_later/a\    DispatchJob.perform_later(1)' "$app/app/services/inject.rb"
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
for checker in scarp steep;do
  for mode in hold state;do
    bash "$dir/delivery_run.sh" "$out/artifact" "$checker" "$mode" "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
ShippingJob.queue_adapter = :test
raise unless ActiveJob::QueueAdapters::TestAdapter === ShippingJob.queue_adapter
c = Customer.create!(name:"Ada")
o = Order.create!(customer:c,total:Money.new(41))
LineItem.create!(order:o,sku:"x",unit_price:Money.new(41))
[o.id.value,o].each do |input|
  job = DispatchJob.new(input)
  raise unless job.current.nil? && job.perform_now == o.summary && job.current == o
end
begin
  DispatchJob.new(-1).perform_now
  raise "missing record returned"
rescue ActiveRecord::RecordNotFound
end
other = DispatchJob.new("external")
begin
  other.perform_now
  raise "unexpected return"
rescue NoMethodError => error
  raise unless other.current == "external" && error.name == :line_items
end
RB
)
ruby -rjson - "$out" <<'RB'
%w[scarp steep].each do |checker|
  a,b = %w[hold state].map do |mode|
    files = Dir["#{ARGV.first}/#{checker}-#{mode}/*/report.json"]
    JSON.parse(File.read(files.max_by { File.basename(File.dirname(_1)).to_i }))
  end
  raise unless a["summary"]["typed"] == 28 && b["summary"]["typed"] == 34
  raise unless a["notes"] == b["notes"] && a["sources"] == b["sources"]
  raise unless a["positions"].map(&:first) == b["positions"].map(&:first)
  raise unless a["positions"].zip(b["positions"]).all? { |x,y| x[1] != "typed" || x.take(3) == y.take(3) }
  e = b["evidence"].find { _1["owner"] == "::DispatchJob" }
  raise unless e["entry"] == ["::Integer | ::Order"] && e["domains"] == ["::Order"]
end
RB
