#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
cat >"$app/app/services/digest_bundle.rb" <<'RB'
class DigestBundle
  def initialize(ids)
    docs = Order.where(id: ids).select(:id, :status)
    comments = Coupon.where(id: ids).select(:id, :percent)
    payload = { docs: docs, comments: comments }
    store_docs!(write_ids: ids, **payload)
  end
  private
  def store_docs!(write_ids:, docs:, comments:)
    docs.each { |doc| index(doc) }
    comments.each { |comment| rank(comment) }
    docs
  end
  def index(doc) = doc.status
  def rank(comment) = comment.percent
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile,lib} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
bundle exec ruby "$dir/task_scope.rb" "$out/artifact" "$out/overlay"
export TASK_SCALARS=1
export JOB_PREFIX=prefix JOB_FORWARD=1 JOB_EXIT=graph JOB_EMPTY=1 JOB_RECEIVER=split
export JOB_CTOR=on
export CTOR_ARRAY=1
export CTOR_CACHE=1
for checker in scarp steep;do
  for mode in base kw flow;do
    export PROJECTION=0 PROJECT_YIELD=0
    if [[ $mode != base ]];then PROJECTION=1;fi
    if [[ $mode == flow ]];then PROJECT_YIELD=1;fi
    bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
for mode in kw flow;do
  ruby "$dir/delivery_audit.rb" "$out" base "$mode" "$out/$mode.json"
done
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-base/5/sig" "$out/$checker-flow/5/sig" >"$out/$checker-pos.json"
  bundle exec ruby -Ilib "$dir/projection_inputs_test.rb" "$out/overlay" "$out/$checker-flow/5/report.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
ruby -rjson - "$out" <<'RB'
{"kw"=>2,"flow"=>7}.each do |mode,n|
  audit = JSON.parse(File.read("#{ARGV.first}/#{mode}.json"))
  raise unless audit["shared"].size == n
  audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
end
RB
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
coupon = Coupon.create!(code:"offer",percent:10)
order = Order.create!(customer:Customer.create!(name:"A"),coupon:,total:Money.new(99))
DigestBundle.new([order.id.value,coupon.id])
partial = Order.where(id:order.id).select(:id,:status).first!
raise unless partial.status == order.status
begin
  partial.total
  raise "expected projection gap"
rescue ActiveModel::MissingAttributeError
end
RB
)
