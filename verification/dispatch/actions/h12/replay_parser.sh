#!/usr/bin/env bash
set -eu
d=verification/dispatch/actions/h12
base=$(realpath "$1")
out=$(realpath "$2")
lib=$(realpath "$3")
tag=$4
test "$base" != "$out"
test ! -e "$out/$tag.json"
unset HOLD
for key in rule:expression sealed_cache '';do
  HOLD="$key" ruby "$d/parser_dispatch.rb" "$base" "$out" "$lib"
  ruby -rjson -e 'r=JSON.parse(File.read(ARGV.first)).fetch("rows");raise unless r.count{|i|i["active"]}=={"rule:expression"=>18,"sealed_cache"=>0,""=>20}.fetch(ARGV.last)' "$out/parser-proof.json" "$key"
done
ruby "$d/atom_dispatch.rb" "$base" "$out" "$lib"
(cd "$out" && DISPATCH_READS="$out/merged.tsv" "$SCARP" check --format=json --results --calls --with-fixes --output="$tag.json") || test $? = 1
ruby "$d/audit.rb" "$out/$5.json" "$out/$tag.json" "$out/$tag-audit.json"
