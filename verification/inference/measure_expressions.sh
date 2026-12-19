#!/usr/bin/env bash
set -euo pipefail
flow=$(dirname "$(realpath "$0")")
peer=$(realpath "${1:?peer}")
prior=$(realpath "${2:?extend_calls output}")
out=$(realpath -m "${3:?fresh output}")
mkdir "$out"
root=$(head -1 "$peer/setup.log")
for layer in normal macro; do
  if [ "$layer" = normal ]; then export NO_MACROS=1; else unset NO_MACROS; fi
  bundle exec ruby "$flow/expression_domains.rb" "$root" "$prior/contexts/sig" "$peer/local/exports.json" "$out/$layer"
done
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$flow/flow_audit.rb" "$root" "$out/$checker.json" "$prior/contexts/sig" "$out/normal/sig" "$out/macro/sig"
done
ruby -rjson - "$out" <<'RUBY'
%w[scarp steep].each do |name|
  previous = {}
  JSON.parse(File.read("#{ARGV.first}/#{name}.json")).each do |r|
    raise unless r["entries"].empty? && r["calls"].size == 314 && r["calls"].all? { _1[1] == "typed" }
    types = r["calls"].zip(r["expressions"]).filter_map { |c,v| [c.first,v[1]] if v.first == "specified" }.tally
    raise if previous.any? { |k,n| types.fetch(k,0) < n }
    p [name,types.values.sum]
    previous = types
  end
end
RUBY
