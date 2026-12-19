#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
cat >"$app/app/services/public_bundle.rb" <<'RB'
class PublicBundle
  def rates(ids)
    rows = Coupon.where(id: ids).select(:id, :percent)
    values(rows: rows)
  end
  def missing(ids)
    rows = Coupon.where(id: ids).select(:id)
    values(rows: rows)
  end
  def labels(ids)
    rows = Coupon.where(id: ids).select(:id, :code)
    codes(rows: rows)
  end
  def values(rows:) = rows.map { |row| row.percent }
  def codes(rows:) = rows.map { |row| row.code }
  def outside(input) = values(rows: input)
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
  PUBLIC_CONTEXT=0 bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-base" >"$out/$checker-base.log"
done
