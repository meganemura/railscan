#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
sed -i '/^  private$/i\  def redispatch\n    context.each { |retry_item| deliver(retry_item) }\n    self\n  end' "$app/app/services/discount_notice.rb"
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
export CTOR_READER=1
export READER_KEYS=$(realpath "$3")
for checker in scarp steep;do
  for mode in base joint;do
    export READER_ROOTS=0
    if [[ $mode == joint ]];then READER_ROOTS=1;fi
    bash "$dir/delivery_run.sh" "$out/overlay" "$checker" state "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" base joint "$out/agreement.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$out/overlay" "$out/$checker-base/5/sig" "$out/$checker-joint/5/sig" >"$out/$checker-pos.json"
  bundle exec ruby -Ilib "$dir/reader_roots_test.rb" "$out/overlay" "$out/$checker-joint/5/report.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
ruby -rjson - "$out/agreement.json" <<'RB'
audit = JSON.parse(File.read(ARGV.first))
raise unless audit["shared"].map { _1.first[1] }.tally == {"forward"=>3,"return"=>3}
audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
RB
