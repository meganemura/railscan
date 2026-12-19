#!/usr/bin/env bash
# Input: job_inventory_fixture.sh output, fresh directory. Requires
# verification/dispatch/actions/exits.rb from ④ e63cc257 or EXIT_RULES.
set -eu
unset DATABASE_URL KEYWORD_FLOW PARTIAL_FLOW
export JOB_OUTCOMES=1
export RAILS_ENV=development
dir="$(cd "$(dirname "$0")" && pwd)"
mkdir "$2"
run=$(realpath "$2")
ruby "$dir/job_keyword_fixture.rb" "$1/scarp" "$run/app"
attr="$PWD/verification/returns/attribute_inputs.rb"
(cd "$run/app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: BARE_CONFIG=1 bundle exec ruby -r./config/environment "$attr" "$run/attributes.json")
for checker in scarp steep; do
  export SIGFACTORY_CHECKER=$checker
  app="$run/$checker"
  cp -r "$run/app" "$app"
  bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app"
  bundle exec ruby -Ilib "$dir/job_inventory.rb" "$app" "$app.json"
  PLUCK_ONLY=1 bundle exec ruby "$dir/job_pluck.rb" "$app" "$app/sig/sigfactory" "$run/attributes.json" "$app-cols"
  bundle exec ruby -Ilib "$dir/job_feedback.rb" "$app" "$app.json" "$app-control" "$app-cols/sig"
  bundle exec ruby -Ilib "$dir/job_keyword_laws.rb" "$app" "$app.json"
  KEYWORD_FLOW=1 PARTIAL_FLOW=1 bundle exec ruby -Ilib "$dir/job_feedback.rb" "$app" "$app.json" "$app-keywords" "$app-cols/sig"
done
ruby "$dir/job_keyword_check.rb" "$run"/{scarp-control,scarp-keywords,steep-control,steep-keywords}/stable.json
