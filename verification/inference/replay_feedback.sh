#!/usr/bin/env bash
# Run on the synthetic job_inventory_fixture.sh output only
set -eu
dir="$(cd "$(dirname "$0")" && pwd)"
inputs=$(realpath "$1")
mkdir "$2"
out=$(realpath "$2")
attr="$PWD/verification/returns/attribute_inputs.rb"
(cd "$inputs/scarp"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: BARE_CONFIG=1 bundle exec ruby -r./config/environment "$attr" "$out/attrs.json")
diff -qr "$inputs/scarp/sig/sigfactory" "$inputs/steep/sig/sigfactory"
PLUCK_ONLY=1 bundle exec ruby "$dir/job_pluck.rb" "$inputs/scarp" "$inputs/scarp/sig/sigfactory" "$out/attrs.json" "$out/columns"
for checker in scarp steep; do
  export SIGFACTORY_CHECKER=$checker
  bundle exec ruby -Ilib "$dir/job_feedback.rb" "$inputs/$checker" "$inputs/$checker.json" "$out/$checker" "$out/columns/sig"
done
ruby -rjson - "$out" <<'RUBY'
states = %w[scarp steep].map do |checker|
  JSON.parse(File.read("#{ARGV.first}/#{checker}/stable.json")).fetch("stable").map { _1["previous"] }
end
raise unless states.uniq.one?
p states.first
RUBY
