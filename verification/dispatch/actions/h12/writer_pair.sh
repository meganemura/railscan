#!/usr/bin/env bash
set -eu
root=$1
sites=$2
probe=$3
out=$4
d=$(dirname "$0")
bundle exec ruby "$d/writer.rb" "$root" "$probe" "$out"
# A change to the writer removes its dependent projection only.
if ! ruby -rjson -e 'exit JSON.parse(File.read(ARGV.first)).fetch("active")' "$out/writer.json"; then
  export HOLD=app/controllers/mod/domains_controller.rb
fi
bundle exec ruby "$d/permit_reads.rb" "$root" "$sites" "$out"
