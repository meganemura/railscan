#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/many_graph.rb" "$o" --scopes
lean --run "$d/ScopeWrite.lean" "$o"
ruby "$d/scope_filter.rb" "$o"
rbs -I "$o/scope_filtered.rbs" validate
sha256sum "$o"/{scope_results.json,scope_paths.json,scope_filtered.rbs}
