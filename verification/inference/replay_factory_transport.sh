#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
app=$(head -1 "$1/setup.log")
source="$2/contexts"
out="$3"
bundle exec ruby "$dir/factory_transport.rb" "$app" "$source" "$2/factory/factory.json" "$out"
dirs=("$source/sig" "$out/identity/sig" "$out/operation/sig")
bundle exec ruby "$dir/slot_matrix.rb" "$app" "$out/slots.json" "${dirs[@]}"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker.json" "${dirs[@]}"
done
ruby -rjson - "$out" <<'RUBY'
%w[scarp steep].each do |checker|
  base,bad,good = JSON.parse(File.read("#{ARGV.first}/#{checker}.json"))
  raise unless bad["lost"].one? && bad["lost"].first.last == "inspect"
  raise unless good["entries"] == base["entries"] && good["calls"] == base["calls"] && good["expressions"] == base["expressions"]
end
RUBY
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment "$dir/factory_instances.rb")
