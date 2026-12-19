#!/usr/bin/env bash
set -eu
d=verification/dispatch/actions/h12
out=$1
ruby "$d/request_fields.rb" "$2" "$out"
cp "$out/params-base.rbs" "$out/sig/sigfactory/action_controller/strong_parameters.rbs"
HOLD="${PATH_HOLD:-username_size}" ruby "$d/path_reads.rb" "$3" "$out" "$out/request-proof.json"
ruby "$d/merge_sites.rb" "$out" "$4" iteration paths
