#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
mkdir -p "$o"
r=$PWD/tmp/r91
export GEM_PATH="$r/kwtools:$(gem env gempath)" PATH="$r/kwtools/bin:$PATH"
ruby "$d/traffic_range.rb" verification/targets/lobsters tmp/r74/fix "$o" "$r/loop4/full_nullable.rbs"
rbs -I "$o/traffic.rbs" validate
ruby "$d/traffic_consumer.rb" tmp/r74/fix "$o"
sha256sum "$o"/{traffic.rbs,full.rbs,samples.json,consumers.json}
