#!/usr/bin/env bash
set -euo pipefail
# Clean shop, compose output, DSL focus, main, flow_audit.rb, fresh output
s=$(realpath "$1")
base=$(realpath "$2")
focus=$(realpath "$3")
main=$(realpath "$4")
audit=$(realpath "$5")
mkdir "$6"
out=$(realpath "$6")
f=$(cd "$(dirname "$0")" && pwd)
lean "$f/StringBody.lean"
for view in checked lostOrder lostslot lostcents lostcast lostdeserialize lostungrouped; do
  ruby "$f/string_body.rb" "$s" "$base/$view" "$out/$view"
done
diff -qr "$out/checked/sig" "$base/checked/sig"
(
  cd "$main"
  unset NOTED
  for reader in scarp steep; do
    SIGFACTORY_CHECKER=$reader bundle exec ruby -Ilib "$audit" "$focus" "$out/$reader.json" "$out/lostOrder/sig"
  done
)
ruby -rjson -e '
  base,out = ARGV
  %w[scarp steep].each do |r|
    old = JSON.parse(File.read("#{base}/#{r}-verified.json")).last
    fresh = JSON.parse(File.read("#{out}/#{r}.json")).first
    raise unless old["calls"].tally == fresh["calls"].tally && old["entries"] == fresh["entries"]
  end
' "$base" "$out"
