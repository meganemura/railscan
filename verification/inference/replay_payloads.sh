#!/usr/bin/env bash
# Input: job_inventory_fixture.sh output, fresh directory.
set -eu
unset DATABASE_URL
export RAILS_ENV=development
dir="$(cd "$(dirname "$0")" && pwd)"
mkdir "$2"
run=$(realpath "$2")
ruby "$dir/job_payload_fixture.rb" "$1/scarp" "$run/app"
if [[ ${VARIANTS:-0} == 1 ]]; then sed -i 's/cursor: "ready"/trace: "ready"/' "$run/app/app/services/exports.rb"; fi
if [[ ${NESTED:-0} == 1 ]]; then
  test "${VARIANTS:-0}" = 1
  sed -i 's/customer: Customer.first!/account: {customer: Customer.first!}/;s/customer: Customer.last!/account: {customer: Customer.last!}/' "$run/app/app/services/exports.rb"
  sed -i 's/payload\[:customer\]/payload[:account][:customer]/' "$run/app/app/jobs/export_job.rb"
fi
for checker in scarp steep; do
  export SIGFACTORY_CHECKER=$checker
  app="$run/$checker"
  cp -r "$run/app" "$app"
  bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app"
  bundle exec ruby -Ilib "$dir/job_inventory.rb" "$app" "$app.json"
  bundle exec ruby -Ilib "$dir/job_payloads.rb" "$app" "$app.json" "$app-check"
  check=job_payload_check.rb
  if [[ ${VARIANTS:-0} == 1 ]]; then check=job_variant_check.rb; fi
  bundle exec ruby -Ilib "$dir/$check" "$app-check/report.json" "$app"
done
diff -qr "$run/scarp-check/outputs" "$run/steep-check/outputs"
(cd "$run/app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment "$dir/job_payload_runtime.rb")
