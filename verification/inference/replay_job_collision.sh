#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
sed -i '/@cursor = cursor/a\    route(coupon) unless bypass?(coupon)' "$app/app/jobs/notify_job.rb"
sed -i '$d' "$app/app/jobs/notify_job.rb"
cat >>"$app/app/jobs/notify_job.rb" <<'RB'
  private
  def bypass?(value) = value.orders.empty?
  def route(value)
    return encode(value) if value.code
    retry_route(value)
  end
  def retry_route(other)
    raise ArgumentError unless other.code
    route(other)
  end
  def encode(row) = row.percent
end
RB
sed -i '/@cursor = cursor/a\    "sample".encode' "$app/app/jobs/notify_job.rb"
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile,lib} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
bundle exec ruby "$dir/task_scope.rb" "$out/artifact" "$out/overlay"
export TASK_SCALARS=1
export JOB_PREFIX=prefix
export JOB_FORWARD=1 JOB_EXIT=graph JOB_EMPTY=1
for checker in scarp steep;do
  for mode in hold split;do
    JOB_RECEIVER="$mode" bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" hold split "$out/agreement.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-hold/5/sig" "$out/$checker-split/5/sig" >"$out/$checker-pos.json"
  JOB_RECEIVER=split bundle exec ruby -r"$dir/job_forward" -r./verification/derive/inventory - "$out/overlay" "$out/$checker-split/5/report.json" <<'RB'
root,file = ARGV
owner = "::NotifyJob"
local = Inventory.measure(root,"#{root}/sig/sigfactory").select { _1[:key].first == owner }
space = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))["namespaces"].find { _1["name"] == "NotifyJob" }
positions = JSON.parse(File.read(file))["positions"]
test = ->(p) { JobForward.solve(owner,local,space,p,"::Coupon").first[:encode] }
raise unless test.call(positions) == "::Coupon"
other = positions.find { _1[2] == ["::String#encode"] }
raise unless other
raise if test.call(positions-[other])
raise if test.call(positions+[other])
raise if test.call(positions-[other]+[[other[0],"typed",["::NotifyJob#encode"],"untyped"]])
RB
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
ruby -rjson - "$out/agreement.json" <<'RB'
audit = JSON.parse(File.read(ARGV.first))
raise unless audit["shared"].size == 4
audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
RB
