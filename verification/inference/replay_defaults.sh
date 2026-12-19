#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
root=$(realpath "$1")
out=$(realpath -m "$2")
(cd "$root/appcopy"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment "$dir/fresh_defaults.rb" "$root/3" "$out")
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$root/appcopy" "$out/$checker.json" "$out/sig"
done
bundle exec ruby -r./verification/derive/inventory - "$root" "$out" <<'RB'
root,out = ARGV
%w[scarp steep].each do |checker|
  a,b = ["#{root}/#{checker}-3.json","#{out}/#{checker}.json"].map { JSON.parse(File.read(_1)).first }
  raise unless %w[entries calls expressions].all? { a.fetch(_1) == b.fetch(_1) }
end
rows = Inventory.measure("#{root}/appcopy","#{out}/sig")
p Inventory.summary(rows)
p rows.filter_map { |r| [r[:key],r[:types]] unless r[:status] == :full }
RB
