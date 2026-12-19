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
    store_docs!(docs: docs, write_ids: ids, comments: comments)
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
  PROJECTION=0 PROJECT_YIELD=0 bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-base" >"$out/$checker-base.log"
  bundle exec ruby -Ilib -r"$dir/delivery_state" - "$out/overlay" "$out/$checker-base/5/report.json" <<'RB'
flow = DeliveryState.new(ARGV.first)
state,proof = flow.projected(JSON.parse(File.read(ARGV.last)).fetch("positions"),[])
raise unless state.empty? && proof.size == 2
RB
done
