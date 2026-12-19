#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
bash "$d/search_bundle.sh" "$o" "$2"
for part in reader_owner owner_filter owner_effects search_extras token_fetch; do
  bash "$d/$part.sh" "$o"
done
sha256sum "$o"/{search_extended.rbs,owners.json,effects_graph.json,token_readers.rbs}
