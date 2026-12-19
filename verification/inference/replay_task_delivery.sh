#!/usr/bin/env bash
# delivery_state output and new directory
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
sed 's/OrderBasedJob/CouponBasedJob/g;s/Order.find/Coupon.find/g' "$dir/../inference/replay_delivery_callback.sh" | sed -n '/^class CouponBasedJob/,/^end$/p' >"$app/app/jobs/coupon_based_job.rb"
cat >"$app/app/jobs/archive_job.rb" <<'RB'
class ArchiveJob < CouponBasedJob
  def perform(coupon)
    @coupon = coupon
    current
  end
  def current = @coupon
end
RB
mkdir -p "$app/lib/tasks"
cat >"$app/lib/tasks/archive.rake" <<'RB'
namespace :archive do
  task coupons: :environment do
    Coupon.newest_first.select(:id).find_each(batch_size: 100) do |coupon|
      ArchiveJob.perform_later(coupon.id)
    end
  end
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile,lib} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
for checker in scarp steep;do
  for mode in task_hold state;do
    bash "$dir/delivery_run.sh" "$out/artifact" "$checker" "$mode" "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
bundle exec ruby -Ilib "$dir/task_revoke.rb" "$out/artifact"
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
c = Coupon.create!(code:"trial",percent:10)
ids = []
Coupon.newest_first.select(:id).find_each(batch_size:100) { |row| ids << row.id }
raise unless ids == [c.id] && Integer === c.id
job = ArchiveJob.new(c.id)
raise unless job.current.nil? && job.perform_now == c && job.current == c
c.destroy!
begin
  ArchiveJob.new(ids.first).perform_now
  raise "missing id unexpectedly returned"
rescue ActiveRecord::RecordNotFound
end
RB
)
ruby -rjson - "$out" <<'RB'
%w[scarp steep].each do |checker|
  a,b = %w[task_hold state].map do |mode|
    files = Dir["#{ARGV.first}/#{checker}-#{mode}/*/report.json"]
    JSON.parse(File.read(files.max_by { File.basename(File.dirname(_1)).to_i }))
  end
  raise unless a["summary"]["typed"] == 34 && b["summary"]["typed"] == 37
  raise unless a.values_at("notes","sources") == b.values_at("notes","sources")
  raise unless a["positions"].map { _1.take(3) } == b["positions"].map { _1.take(3) }
  changes = a["positions"].zip(b["positions"]).reject { |x,y| x == y }
  raise unless changes.size == 1 && changes.first.first.first.last == "current"
  raise unless b["state"].to_h[["::ArchiveJob","ivar","@coupon"]] == "(::Coupon)?"
end
RB
