#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/assoc_deps.rb" "$o"
ruby "$d/assoc_edge_audit.rb" "$o"
sed '/^def main /,$d' "$d/AssocDeps.lean" >"$o/AssocDeps.lean"
(cd "$o"; lean -o AssocDeps.olean AssocDeps.lean)
LEAN_PATH="$o" lean --run "$d/AssocEdgeAudit.lean" "$o"
lean --run "$d/AssocDeps.lean" "$o"
ruby "$d/assoc_filter.rb" "$o"
sha256sum "$o"/{assoc_edges.json,assoc_tokens.json,assoc_rules.json,assoc_order.json,assoc_cuts.json,assoc_lost.json}
