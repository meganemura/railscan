#!/usr/bin/env bash
set -euo pipefail
o=$1
mkdir "$o"
for shape in bottom empty; do
  dir="$o/$shape"
  mkdir -p "$dir/sig"
  cat > "$dir/Steepfile" <<'CONFIG'
target :sample do
  signature "sig"
  check "case.rb"
end
CONFIG
  head='(*bot, **bot)'
  if [[ $shape == empty ]]; then head='()'; fi
  printf 'class Sample\n  def signed_in?: %s ?{ (?) -> untyped } -> bool\nend\n' "$head" >"$dir/sig/sample.rbs"
  cat > "$dir/case.rb" <<'RUBY'
# @type var unknown: untyped
unknown = 1
s = Sample.new
s.signed_in?
s.signed_in? { 1 }
s.signed_in?(1)
s.signed_in?(x: 1)
s.signed_in?(unknown)
s.signed_in?(x: unknown)
s.signed_in?(**{})
RUBY
  (cd "$dir"; steep check -j 1 >log || test $? = 1; grep '^case.rb:' log)
done
