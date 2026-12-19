#!/usr/bin/env bash
# Synthetic only. The live mutation is confined to a disposable process.
set -eu
dir=$(dirname "$(realpath "$0")")
out=$(realpath "$1")
bundle exec ruby -Ilib -r"$dir/delivery_state" - "$out" <<'RB'
root = ARGV.fetch(0)
flow = DeliveryState.new("#{root}/artifact")
lib = $LOADED_FEATURES.find { _1.end_with?("/delivery_boot.rb") }
require "open3"
program = <<~'CHILD'
  raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
  ActiveRecord::Schema.verbose = false
  load "db/schema.rb"
  Rails.application.eager_load!
  c = Coupon.create!(code:"trial",percent:10)
  snapshots = [DeliveryBoot.snapshot]
  raise unless ArchiveJob.new(c.id).perform_now == c
  ArchiveJob.around_perform do |job,run|
    job.arguments[0] = "late"
    run.call
  end
  raise unless ArchiveJob.new(c.id).perform_now == "late"
  snapshots << DeliveryBoot.snapshot
  File.write(ARGV.first,JSON.generate(snapshots))
CHILD
file = "#{root}/boot-check.json"
Bundler.with_unbundled_env do
  stdout,stderr,status = Open3.capture3({"RAILS_ENV"=>"test","DATABASE_URL"=>"sqlite3::memory:"},
    "bundle","exec","ruby","-r./config/environment","-r#{lib}","-",file,chdir:"#{root}/source",stdin_data:program)
  raise stderr unless status.success?
end
states = JSON.parse(File.read(file),symbolize_names:true).map do |snapshot|
  snapshot.transform_values { _1.transform_keys(&:to_s) }
end
a,b = states.map { flow.solve([],[],"state",snapshot:_1).first }
k = ["::ArchiveJob",:arg,0]
peer = ["::NotifyJob",:arg,0]
raise [a,b].inspect unless a[k] == "::Coupon" && !b.key?(k) && a[peer] == "::Coupon" && b[peer] == "::Coupon"
raise if b.key?(["::ArchiveJob",:ivar,:@coupon])
%w[primary_key reader].each do |entry|
  edited = Marshal.load(Marshal.dump(states.first))
  edited[:models]["::Coupon"][entry.to_sym] = "changed"
  result = flow.solve([],[],"state",snapshot:edited).first
  raise if result.key?(k) || result[peer] != "::Coupon"
end
p [a.size,b.size]
RB
ruby -rjson - "$out" <<'RB'
root = ARGV.first
JSON.parse(File.read("#{root}/boot-check.json")).each_with_index do |snapshot,i|
  File.write("#{root}/snap#{i}.json",JSON.generate(snapshot))
end
RB
for i in 0 1;do
  DELIVERY_SNAPSHOT="$out/snap$i.json" bash "$dir/delivery_run.sh" "$out/artifact" scarp state "$out/live$i" >"$out/live$i.log"
done
ruby -rjson - "$out" <<'RB'
a,b = %w[live0 live1].map do |stage|
  files = Dir["#{ARGV.first}/#{stage}/*/report.json"]
  JSON.parse(File.read(files.max_by { File.basename(File.dirname(_1)).to_i }))
end
raise unless a["notes"] == b["notes"] && a["boot_sha"] != b["boot_sha"]
lost = a["state"] - b["state"]
raise unless lost.size == 5 && lost.all? { _1.first.first == "::ArchiveJob" }
raise unless (b["state"] - a["state"]).empty?
p [a["summary"],b["summary"]]
RB
