#!/usr/bin/env bash
set -euo pipefail
# Inputs from template_args.md, role_replay.md, callback_tuple.md,
# generated_status.sh and scope_read.md. Require a fresh output.
d=verification/derive/peer6/m7
app=$1
args=$2
roles=$3
callback=$4
rails=$5
joined=$6
scope=$7
out=$8
mkdir "$out"
export LEAN_PATH="$out:$LEAN_PATH"
compile_core() {
  sed '/^def main/,$d' "$d/$1.lean" >"$out/$2.lean"
  lean -o "$out/$2.olean" "$out/$2.lean"
}
compile_core TemplateArgs TemplateCore
compile_core TemplateReaderPath ReaderPathCore
compile_core GeneratedStatus GeneratedStatusCore
lean "$d/ToggleStatus.lean"
ruby "$d/fts.rb" "$app" "$args" "$out/fts.json"
lean --run "$d/Fts.lean" "$joined" "$scope" "$out/fts.json"
ruby "$d/form.rb" "$app" "$roles/sig" "$out/fts.json" "$out/form.json"
lean --run "$d/Form.lean" "$joined" "$scope" "$out/form.json"
ruby "$d/template_reader_path.rb" "$app" "$roles" "$out/form.json" "$out/chain.json"
lean --run "$d/TemplateReaderPath.lean" "$joined" "$scope" "$out/chain.json"
ruby "$d/request_search.rb" "$callback" "$joined" "$out/chain.json" "$out/request"
lean --run "$d/RequestSearch.lean" "$out/request/joined.json" "$scope" "$out/chain.json" "$joined" "$out/request/changes.json"
ruby "$d/request_search_mri.rb" "$app"
ruby "$d/toggle_status.rb" "$rails" "$callback" "$out/toggle"
ruby "$d/request_merge.rb" "$callback" "$out/request" "$out/toggle" "$out/merge"
for name in request merge; do
  ruby "$d/effective.rb" "$out/$name" "$out/$name/effective" logger forwardable tempfile
done
cmp "$out/request/effective/effective.json" "$out/merge/effective/effective.json"
(cd "$out" && sha256sum -c <<'SUM'
174606f2e3574cd38789f4c2d302ef7bfd8605b9ef2264980af198e7e17e0a29  merge/merge.json
66003507dd0c1ec051fb532cdccafbd1848bd7b658e3cf94c06266a9b2bb7628  merge/effective/effective.json
SUM
)
compile_core RequestSearch RequestCore
lean --run "$d/SearchAlias.lean" "$out/merge/sig/oauth_request_value.rbs"
