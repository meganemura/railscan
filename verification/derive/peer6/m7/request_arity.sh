#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
out=$1
lean --run "$d/RequestArity.lean" "$out"
ruby "$d/request_arity.rb" "$out"
rbs -I "$out" validate
sha256sum "$out"
