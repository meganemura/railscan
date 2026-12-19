#!/usr/bin/env bash
set -eu
d=verification/dispatch/actions/h12
out=$2
ruby $d/generated_inputs.rb "$1" "$2" "$3" "$4"
GENERATED=1 ruby $d/nested.rb "$4" "$out"
ruby $d/parent_reads.rb "$out"
ruby $d/merge_sites.rb "$out" "$5" iteration paths conversion remaining parents assignments generated
