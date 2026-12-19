#!/usr/bin/env bash
# Run in a fresh archive with verification/{derive,returns} installed.
set -eu
unset DATABASE_URL
export RAILS_ENV=development
dir="$(cd "$(dirname "$0")" && pwd)"
mkdir "$1"
run="$(cd "$1" && pwd)"
app="$run/app"
ruby "$dir/job_fixture.rb" "$app" "$PWD/test/fixture/shop"
bundle exec ruby -Ilib "$dir/job_laws.rb"
attr="$PWD/verification/returns/attribute_inputs.rb"
(cd "$app"
 ruby bin/rails db:schema:load
 bundle exec ruby -r./config/environment "$dir/job_boot.rb" "$run/boot.json"
 RAILS_ENV=test DATABASE_URL=sqlite3::memory: BARE_CONFIG=1 bundle exec ruby -r./config/environment "$attr" "$run/attributes.json")
for checker in scarp steep; do
  export SIGFACTORY_CHECKER="$checker"
  for mode in normal unknown; do
    part="$run/$checker-$mode"
    mkdir -p "$app/.sigfactory"
    for variant in "baseline-$mode" "$mode"; do
      bundle exec ruby -Ilib "$dir/job_rounds.rb" "$app" "$run/boot.json" "$run/$checker-$variant" "$variant"
    done
    cp "$part/facts.json" "$app/.sigfactory/facts.json"
    bundle exec ruby -Ilib "$dir/job_specializations.rb" "$app" "$part" "$part-report" "$run/attributes.json" "$run/$checker-baseline-$mode/sig"
  done
done
