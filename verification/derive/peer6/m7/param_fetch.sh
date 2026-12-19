#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
mkdir -p "$o"
export LEAN_PATH="$o"
lean -o "$o/HashFetch.olean" "$d/HashFetch.lean"
lean -o "$o/ParamFetch.olean" "$d/ParamFetch.lean"
{
  echo 'import ParamFetch'
  for t in normal envelope other conditional restrictEnvelope generated outputs; do
    echo "#print axioms ParamFetch.$t"
  done
} >"$o/Audit.lean"
lean "$o/Audit.lean"
lean --run "$d/ParamFetch.lean" >"$o/key.rbs"
rbs -I "$o/key.rbs" validate
ruby "$d/param_fetch.rb" "$o/key.rbs"
