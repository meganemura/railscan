#!/usr/bin/env bash
# Rebuild the six-ledger extension from frozen research inputs; no application boot.
set -euo pipefail
d=$(realpath "$(dirname "$0")")
core=$(realpath "$1")
r=$(realpath "$2")
base=$(realpath "$3")
app=$(realpath "$4")
mkdir "$5"
out=$(realpath "$5")
export LEAN_PATH="$out"
(
 cd "$out"
 cp "$core"/{SourceExits,Body,Terminal,Clean,More}.lean .
 cp "$r/tx8/Translation.lean" "$r/sql/"{Cleanup,SingleYield}.lean .
 sha256sum -c <<'HASH'
d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac  SourceExits.lean
c873127b24f5af98deee5ed39eab6c1d8f2994a9ab21de90d1b88914a4d83869  Body.lean
f6c91c2f4341d97fbcf58328b2e3b01f521841544050b221908c459b160febc5  Terminal.lean
8920b306ee7818f5f88e75640be901f6c7f1cc2d2ffd44c2381bfb95eaeb4989  Clean.lean
55b12e5a49fe9ab4e751db3d626dbe09722ef47ce2d4a898360cecfa26fa6a51  More.lean
bd19a5adbafc02690a77468d16f267cdacd50259aaa8232df18a1766e2eb4ec8  Translation.lean
b9d04b2cd56bf995db71b574bc0379354d7198026339e66dc633e5211777e2c5  Cleanup.lean
53cf8cb701cf1353b855f699f1b37c1fa3f8134f4afe64143578d090563c6a98  SingleYield.lean
HASH
 cp "$d"/{Layers,CleanupReturn}.lean .
 sed '/^def main/,$d' Layers.lean >ScopeLayers.lean
 sed '/^def main/,$d' "$d/Text.lean" >TextCore.lean
 sed '/^def main/,$d' "$d/Saturation.lean" >SatCore.lean
 for mod in SourceExits Body Terminal Clean More Translation Cleanup SingleYield Layers ScopeLayers TextCore SatCore CleanupReturn; do
   lean -DmaxHeartbeats=3000000 -o "$mod.olean" "$mod.lean"
 done
 for mod in Header ForwardKeys Chain YieldReturn CallScope Saturation Manifest PairText Containers; do
   lean "$d/$mod.lean"
 done
) | tee "$out/lean.log"
if grep -q sorryAx "$out/lean.log"; then exit 1; fi
(cd "$r/tx8" && sha256sum -c <<'HASH'
8f31f6efe3896bd893dcea8ebdfb107ccd934c5828fe2dde3a1d60a9d14ecbbc  inventory.rb
ec560dafdb59c12e21996868a102b72987491db5e80de537b34cb64ecab413e1  lower.rb
a6a27d6da7d835b3b5e2cc1ad8befc2bd2fe9681b96e5696e359118907432a34  witness.rb
HASH
)
cp "$r/wbfacts.json" "$out/"
mkdir "$out/doc"
cp "$r/doc/all.tsv" "$out/doc/"
ruby "$d/header.rb" "$(dirname "$(gem which rack/request)")" "$out/rack"
lean --run "$d/Header.lean" "$out/rack/0.json"
ruby "$d/pair_text.rb" "$r/tx8" "$out/rack/0.rbs" "$out/pair"
ruby "$d/containers.rb" "$app" "$out/doc/all.tsv" "$out/container2"
ruby "$d/session_flow.rb" "$app" "$out/container2/all.tsv" "$out/rack/0.rbs" "$out/session2"
ruby "$d/manual.rb" "$app" "$out/session2/all.tsv" "$out/manual"
ruby "$d/timer.rb" "$app" "$out/manual/all.tsv" "$r/duration.rb" "$out/timer"
ruby "$d/forms.rb" "$app" "$out/timer/all.tsv" "$out/wbfacts.json" "$out/forms"
ruby "$d/turbo.rb" "$app" "$out/wbfacts.json" "$out/forms/all.tsv" "$out/turbo"
ruby "$d/saturate.rb" "$out" "$out/sat2" turbo
ruby "$d/manifest.rb" "$r/order3/evidence_order.rb" "$out" "$out/manifest"
for i in 0 5; do
  dest="$out/run$i"
  ruby "$d/whole.rb" "$r/full.tgz" "$base" "$r/attr/five" "$r/rv/expanded.rbs" "$dest" \
    "$r/ov3/pair.rbs" "$r/join2/all.rbs" "$r/sr3/all.tsv" "$r/shared/all.tsv" \
    "$out"/{doc,container2,session2,manual,timer,forms}/all.tsv "$out/sat2/tests.json" "$i" "$out/turbo/all.tsv"
  ruby "$d/effective.rb" "$dest" "$out/effective$i"
  ruby "$d/chain.rb" "$r/tx8" "$app" "$dest/sig" "$out/chain$i.json"
done
ruby "$d/proxy.rb" "$out/run0" "$r/full.tgz" "$out/proxy" "$app"
ruby "$d/effective.rb" "$out/proxy" "$out/effproxy"
cmp "$out"/{effective0,effproxy}/effective.json
ruby "$d/safe_reader.rb" "$r/tx8" "$app" "$out/run0/sig" "$out/reader.json"
