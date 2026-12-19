#!/usr/bin/env bash
set -euo pipefail
d=verification/derive/peer6/m7
r=$1
out=$2
facts=$3
plan=$4
ledger=$5
tails=$6
scope=$7
mkdir "$out"
export LEAN_PATH="$out:$r:$LEAN_PATH"
compile_core() {
  sed '/^def main/,$d' "$d/$1.lean" >"$out/$2.lean"
  lean -o "$out/$2.olean" "$out/$2.lean"
}
inputs=("$r/request/joined.json" "$scope" "$r/chain.json")
lean --run "$d/ReadFormals.lean" "${inputs[@]}"
compile_core ReadFormals FormalCore
ruby "$d/raw_views.rb" "$r/merge" "$r/request/joined.json" "$out/raw.json"
inputs+=("$out/raw.json" "$r/merge")
compile_core RawViews RawViewsCore
lean --run "$d/ViewInventory.lean" "${inputs[@]}"
compile_core BlockResult BlockResultCore
ruby "$d/site_block.rb" "$facts" "$plan" "$ledger" "$tails" "$r" "$out/blocks.json"
lean --run "$d/SiteBlock.lean" "${inputs[@]}" "$out/blocks.json"
compile_core SiteBlock SiteBlockCore
ruby "$d/span_sites.rb" "$facts" "$out/blocks.json" "$out/spans.json"
lean --run "$d/SpanSites.lean" "$facts" "$out/blocks.json" "$out/spans.json"
lean -o "$out/EditorOptions.olean" "$d/EditorOptions.lean"
lean --run "$d/EditorReadback.lean" "${inputs[@]}"
lean "$d/SiteContract.lean"
