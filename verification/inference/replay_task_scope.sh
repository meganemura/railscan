#!/usr/bin/env bash
# replay_task_keywords output, fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
cat >>"$app/app/models/coupon.rb" <<'RB'

class Coupon
  def self.eligible
    left_outer_joins(:orders).where("orders.id IS NULL").distinct
  end
  def self.condition_builder = where
end
RB
sed -i 's/Coupon.newest_first/Coupon.eligible/g' "$app/lib/tasks/archive.rake"
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile,lib} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
bundle exec ruby "$dir/task_scope.rb" "$out/artifact" "$out/overlay"
for checker in scarp steep;do
  for mode in artifact overlay;do
    bash "$dir/delivery_run.sh" "$out/$mode" "$checker" state "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" artifact overlay "$out/agreement.json"
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
coupon = Coupon.create!(code:"offer",percent:10)
raise unless Coupon.eligible.is_a?(ActiveRecord::Relation) && Coupon.eligible.klass == Coupon
raise if Coupon.condition_builder.is_a?(ActiveRecord::Relation)
ids = []
Coupon.eligible.select(:id).find_each(batch_size:100) { |c| ids << c.id }
raise unless ids == [coupon.id] && ArchiveJob.new(ids.first).perform_now == coupon
Order.create!(customer:Customer.create!(name:"Ada"),coupon:,total:Money.new(41))
raise unless Coupon.eligible.empty?
RB
)
bundle exec ruby "$dir/task_scope_test.rb" "$out/artifact"
ruby -rjson - "$out" <<'RB'
root = ARGV.first
proof = JSON.parse(File.read("#{root}/overlay/scope.json"))
raise unless proof.fetch("changes").map { _1.values_at("owner","name") } == [["::Coupon","eligible"]]
audit = JSON.parse(File.read("#{root}/agreement.json"))
raise unless audit["shared"].map { _1.first[1] }.tally == {"arg"=>4,"return"=>4,"ivar"=>2}
audit["results"].each do |r|
  raise unless r["baseline"]["typed"] == 35 && r["after"]["typed"] == 44
  raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?)
end
RB
