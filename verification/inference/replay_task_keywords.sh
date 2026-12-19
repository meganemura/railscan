#!/usr/bin/env bash
# replay_task_delivery output, fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
sed -i 's/perform(coupon)/perform(coupon, force: false)/' "$app/app/jobs/archive_job.rb"
cat >"$app/app/jobs/notify_job.rb" <<'RB'
class NotifyJob < CouponBasedJob
  def perform(coupon, minimum:, cursor:)
    @coupon = coupon
    current
  end
  def current = @coupon
end
RB
cat >>"$app/lib/tasks/archive.rake" <<'RB'
namespace :archive do
  task more: :environment do
    cursor = ENV["CURSOR"]
    Coupon.newest_first.find_each do |coupon|
      NotifyJob.perform_later(coupon, minimum: 3, cursor: cursor)
    end
    Coupon.newest_first.select(:id).find_each do |coupon|
      ArchiveJob.perform_later(coupon.id, force: true)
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
bundle exec ruby -Ilib "$dir/task_keywords_test.rb" "$out/artifact"
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
c = Coupon.create!(code:"trial",percent:10)
raise unless ArchiveJob.new(c.id).perform_now == c
raise unless ArchiveJob.new(c.id,force:true).perform_now == c
[nil,"external",1].each do |value|
  raise unless NotifyJob.new(c,minimum:3,cursor:value).perform_now == c
end
RB
)
ruby -rjson - "$out" <<'RB'
%w[scarp steep].each do |checker|
  a,b = %w[task_hold state].map do |mode|
    paths = Dir["#{ARGV.first}/#{checker}-#{mode}/*/report.json"]
    JSON.parse(File.read(paths.max_by { File.basename(File.dirname(_1)).to_i }))
  end
  raise unless a["summary"]["typed"] == 34 && b["summary"]["typed"] == 42
  raise unless a.values_at("sources","notes") == b.values_at("sources","notes")
  raise unless a["positions"].map { _1.take(3) } == b["positions"].map { _1.take(3) }
  changes = a["positions"].zip(b["positions"]).reject { |x,y| x == y }
  raise unless changes.size == 2 && changes.all? { _1.first.first.last == "current" }
end
RB
