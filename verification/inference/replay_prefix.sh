#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
sed -i '/@coupon = coupon/a\    @clock = Time.now.utc\n    @floor = minimum\n    @cursor = cursor
/def current/a\  def clock = @clock\n  def floor = @floor\n  def cursor_value = @cursor' "$app/app/jobs/notify_job.rb"
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile,lib} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
bundle exec ruby "$dir/task_scope.rb" "$out/artifact" "$out/overlay"
export TASK_SCALARS=1
for checker in scarp steep;do
  for mode in single prefix;do
    JOB_PREFIX="$mode" bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" single prefix "$out/agreement.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-single/5/sig" "$out/$checker-prefix/5/sig" >"$out/$checker-pos.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
ruby -rjson - "$out" <<'RB'
root = ARGV.first
audit = JSON.parse(File.read("#{root}/agreement.json"))
raise unless audit["shared"].map { _1.first[1] }.tally == {"return"=>1,"ivar"=>1}
audit["results"].each do |r|
  raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?)
end
rows = JSON.parse(File.read("#{root}/scarp-pos.json"))
raise if rows.values.any? { _1["counts"].values_at("lost","changed").compact.any? }
raise unless rows["ivar"]["rows"].any? { |k,s,*| k.last == "@cursor" && s == "held" }
RB
