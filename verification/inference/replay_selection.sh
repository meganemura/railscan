#!/usr/bin/env bash
# Inputs: EXTENDED=1 replay_callers output and new output
set -eu
unset DATABASE_URL
export RAILS_ENV=development
dir="$(cd "$(dirname "$0")" && pwd)"
mkdir "$2"
run=$(realpath "$2")
app="$run/app"
mkdir "$app"
for item in app test config bin vendor db Steepfile Gemfile Gemfile.lock Rakefile; do
  cp -r "$1/app/$item" "$app/"
done
cat >> "$app/test/support/aggregate_examples.rb" <<'SRC'
class AggregateExamples
  def ordered
    Order.group(:status).order(:status).count
  end
end
SRC
SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app"
attr="$PWD/verification/returns/attribute_inputs.rb"
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: BARE_CONFIG=1 bundle exec ruby -r./config/environment "$attr" "$run/attrs.json")
for checker in scarp steep; do
  export SIGFACTORY_CHECKER=$checker
  base="$run/$checker"
  mkdir "$base"
  cp -r "$1/$checker-generic" "$base/initial"
  cp "$app/sig/sigfactory/aggregate_examples.rbs" "$base/initial/sig/"
  NOTED=1 bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$base/raw.json" "$base/initial/sig"
  for preserve in 0 1; do
    PRESERVE_GROUP=$preserve bundle exec ruby "$dir/group_interfaces.rb" "$app" "$base/raw.json" "$run/attrs.json" "$base/initial/sig" "$base/group$preserve"
    bundle exec ruby "$dir/filter_interfaces.rb" "$app" "$1/$checker/proof.json" "$base/initial/protocols.json" "$base/group$preserve/sig" "$base/both$preserve"
  done
  bundle exec ruby "$dir/filter_interfaces.rb" "$app" "$1/$checker/proof.json" "$base/initial/protocols.json" "$base/initial/sig" "$base/fresh" "$base/group0/groups.json"
  NOTED=1 bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$base.json" "$base"/{initial,group0,fresh,both0,both1}/sig
done
ruby "$dir/query_selection.rb" "$run/choices.json" "$run"/{scarp,steep}.json
