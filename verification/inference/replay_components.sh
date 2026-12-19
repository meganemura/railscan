#!/usr/bin/env bash
# Arguments: replay_all directory, extend_calls directory, fresh output
set -eu
unset DATABASE_URL
export RAILS_ENV=development
dir="$(cd "$(dirname "$0")" && pwd)"
prior=$(head -1 "$1/setup.log")
mkdir "$3"
run="$(cd "$3" && pwd)"
app="$run/app"
ruby "$dir/job_ring_fixture.rb" "$app" "$PWD/test/fixture/shop"
attr="$PWD/verification/returns/attribute_inputs.rb"
(cd "$app"
 ruby bin/rails db:schema:load
 bundle exec ruby -r./config/environment "$dir/job_boot.rb" "$run/boot.json"
 RAILS_ENV=test DATABASE_URL=sqlite3::memory: BARE_CONFIG=1 bundle exec ruby -r./config/environment "$attr" "$run/attributes.json")
for checker in scarp steep; do
  export SIGFACTORY_CHECKER="$checker"
  bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.fetch(0));exit Sigfactory::CLI.new.run(["rbs"])' "$app"
  for variant in normal components; do
    part="$run/$checker-$variant"
    bundle exec ruby -Ilib "$dir/job_rounds.rb" "$app" "$run/boot.json" "$part" "$variant"
    bundle exec ruby -Ilib "$dir/job_specializations.rb" "$app" "$part" "$part-report" "$run/attributes.json" "$run/$checker-normal/sig"
    bundle exec ruby -Ilib "$dir/job_join.rb" "$prior" "$2/contexts" "$app" "$run/$checker-normal/sig" "$part-report" "$part-joined"
  done
  bundle exec ruby -Ilib "$dir/job_component_laws.rb" "$app" "$run/$checker-normal"
  left="$run/$checker-normal-joined/stage1/sig"
  right="$run/$checker-components-joined/stage1/sig"
  NOTED=1 bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$run/$checker.json" "$left" "$right"
  bundle exec ruby "$dir/slot_matrix.rb" "$app" "$run/$checker-slots.json" "$left" "$right"
done
diff -qr "$run/scarp-components-joined/stage1/sig" "$run/steep-components-joined/stage1/sig"
cp -r "$app" "$run/bad"
printf 'class UnresolvedInput; def post(value) = AuditJob.perform_later(value); end\n' >"$run/bad/app/services/unresolved_input.rb"
for checker in scarp steep; do
  SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/job_rounds.rb" "$run/bad" "$run/boot.json" "$run/$checker-bad" components
  ruby -rjson -e 'raise unless JSON.parse(File.read(ARGV.first)).fetch("rounds").last.fetch("proposals").empty?' "$run/$checker-bad/jobs.json"
done
