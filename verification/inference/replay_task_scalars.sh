#!/usr/bin/env bash
# replay_task_keywords output; new directory
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
cp -r "$1/artifact" "$out/artifact"
sed -i '/cursor = ENV/a\    threshold = ActiveRecord::Base.connection.select_one("SELECT MAX(percent) AS upper FROM coupons;")["upper"].to_i' "$out/artifact/lib/tasks/archive.rake"
sed -i 's/minimum: 3/minimum: threshold/' "$out/artifact/lib/tasks/archive.rake"
for checker in scarp steep;do
  for i in 0 1;do
    TASK_SCALARS=$i bash "$dir/delivery_run.sh" "$out/artifact" "$checker" state "$out/$checker-$i" >"$out/$checker-$i.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" 0 1 "$out/agreement.json"
bundle exec ruby "$dir/task_scalars_test.rb" "$out/artifact"
(cd "$1/source"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
def threshold
  ActiveRecord::Base.connection.select_one("SELECT MAX(percent) AS upper FROM coupons;")["upper"].to_i
end
raise unless threshold == 0
c = Coupon.create!(code:"offer",percent:10)
raise unless threshold == 10 && NotifyJob.new(c,minimum:threshold,cursor:nil).perform_now == c
RB
)
