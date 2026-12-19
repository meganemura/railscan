#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/attribute_sites.rb" verification/targets/lobsters "$o"
lean --run "$d/AttributeReader.lean" "$o"
ruby "$d/attribute_probe.rb" "$o"
ruby "$d/attribute_read.rb" "$@"
