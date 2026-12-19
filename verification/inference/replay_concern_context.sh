#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
file="$app/app/controllers/filter_controller.rb"
mkdir -p "$app/app/controllers/concerns"
sed -n '/^  def load_customer/,$p' "$file" > "$app/app/controllers/concerns/loadable.rb"
sed -i '1i module Loadable\n  extend ActiveSupport::Concern\n  included do\n    before_action :load_customer\n  end' "$app/app/controllers/concerns/loadable.rb"
sed -i '/^  before_action :load_customer/,$d' "$file"
printf "  include Loadable\nend\n" >> "$file"
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile,lib} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
bundle exec ruby "$dir/task_scope.rb" "$out/artifact" "$out/overlay"
root="$out/overlay"
export PARAM_CLOSED=1 PARAM_KEYS=1
export PARAM_COUNTS=1
(cd "$app" && COUNT_BOOT="$out/boot.json" RAILS_ENV=development bundle exec ruby bin/rails runner "$dir/count_boot.rb")
export COUNT_BOOT="$out/boot.json"
export COUNT_SCOPES=1
export COUNT_BRANCHES=1
export QUERY_EFFECTS=1
export COUNT_REGION=1
export COUNT_TOTAL=1
export COUNT_LAZY=1
export COUNT_ARITHMETIC=1
export COUNT_FAMILY=1
export COUNT_INTERSECTION=1
for checker in scarp steep;do
  for mode in control checked;do
    CONTEXT_INPUT=1 CALLBACK_CONTEXT=1 CONCERN_CONTEXT=$([[ $mode == checked ]] && echo 1 || echo 0) bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" control checked "$out/audit.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-control/1/sig" "$out/$checker-checked/1/sig" >"$out/$checker-pos.json"
  bundle exec ruby -Ilib "$dir/concern_context_test.rb" "$root" "$out/$checker-checked/1/report.json"
done
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
