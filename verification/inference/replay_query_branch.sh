#!/usr/bin/env bash
# Run from a sigfactory checkout with the Shop bundle installed.
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$1"
out=$(realpath "$1")
(cd test/fixture/shop && bundle exec ruby "$dir/request_assignment_test.rb") >"$out/query"
(cd test/fixture/shop && bundle exec ruby "$dir/branch_writer_test.rb" "$out/writer.rbs") >"$out/writer"
export BUNDLE_GEMFILE="$PWD/Gemfile"
cd "$out"
mkdir sig
printf "target :probe do\n  signature 'sig'\n  check 'client.rb'\nend\n" > Steepfile
cat >sig/inputs.rbs <<'RBS'
module ActionController
  class Parameters
  end
end
module ActiveModel
  class Error
  end
end
RBS
sed -n '/^type sf_query_value/,/^end$/p' query >>sig/inputs.rbs
cat writer.rbs >>sig/inputs.rbs
for name in accepted rejected; do
  type=::sf_query_value
  if [ "$name" = rejected ]; then type='::String?'; fi
  cat >client.rb <<RB
# @type var result: $type
result = SelectionController.new.outer
# @type var output: String
output = (Entry.new.handle = "missing")
p result, output
RB
  for checker in scarp steep; do
    log="$checker-$name.log"
    status=0
    bundle exec "$checker" check --severity-level=hint >"$log" 2>&1 || status=$?
    if [ "$name" = accepted ]; then
      test "$status" = 0
    else
      test "$status" = 1
      grep -q 'client.rb:2:0:.*Cannot assign' "$log"
      grep -q 'Detected 1 problem' "$log"
    fi
    echo "$checker $name: $status"
  done
done
