#!/usr/bin/env bash
set -euo pipefail
d=verification/derive/peer6/m7
r=$1
app=$2
out=$3
mkdir "$out"
m=$r/reqall2
export LEAN_PATH="$out:$r/inventory4:$m:$r/vbind1:$r/host1:$r/viewproof1:$r/alias_scope1:$r/rev4"
core() {
  sed '/^def main/,$d' "$d/$1.lean" >"$out/$2.lean"
  lean -o "$out/$2.olean" "$out/$2.lean"
}
lean -o "$out/SiteContract.olean" "$d/SiteContract.lean"
ruby "$d/ripper_origins.rb" "$app" "$r/rails" "$out/ripper.json"
lean --run "$d/AnchoredOrigins.lean" "$app" "$r/rails" "$out/ripper.json" "$m/request/joined.json" "$r/scope_read1/scope.json"
ruby "$d/authored_origins.rb" "$app" "$r/cross2/inventory.json" "$m/merge/certificate.json" "$out/authors.json"
lean --run "$d/AuthoredOrigins.lean" "$app" "$out/authors.json" "$m/merge/certificate.json" "$m/merge/effective/effective.json"
ruby "$d/macro_sources.rb" "$app" "$r/rails" "$out/authors.json" "$out/events.json"
core AuthoredOrigins AuthorsCore
lean --run "$d/OriginClosure.lean" "$app" "$r/rails" "$out/authors.json" "$out/events.json" "$out/links.json"
ruby "$d/source_cut.rb" "$out/links.json" "$r/cross2/inventory.json" "$r/rolefull2/final/decoded.json" "$out/masks.json"
core AliasMask MaskCore
lean --run "$d/SourceCut.lean" "$out/links.json" "$out/masks.json"
ruby "$d/predict_hosts.rb" "$r/wbfacts.json" "$out/ripper.json" "$out/events.json" "$r/abstract_helpers.rb" "$r/host1/grid.json.plan" "$out/predicted.json"
lean --run "$d/PredictedPool.lean" "$out/predicted.json" "$r/host1/grid.json.plan" "$m/request/joined.json"
(cd "$out" && sha256sum -c <<'SUM'
1eea68be750fba4d049fe97b20a76a26762b5c297299a1000f7724ed8b0de029  masks.json
9dd739b123533140d1bd342ebe4b48b4abeab214f01bece6bf0032951c3b048d  predicted.json
SUM
)
