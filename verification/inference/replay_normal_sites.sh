#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$3"
for key in sites no-columns; do
  bundle exec ruby "$dir/normal_site_results.rb" "$1/appcopy" "$1/run/wide" "$2/$key.json" "$3/$key"
done
diff -qr "$1/run/wide/sig" "$3/no-columns/sig"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$1/appcopy" "$3/sites/$checker.json" "$3/sites/sig"
done
ruby -rjson - "$1/run" "$3/sites" <<'RB'
%w[scarp steep].each do |checker|
  a,b = ARGV.map { JSON.parse(File.read("#{_1}/#{checker}.json")).last }
  raise unless %w[entries calls expressions].all? { a[_1] == b[_1] }
end
RB
