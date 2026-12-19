#!/usr/bin/env bash
set -eu
d=verification/derive/peer6/m7
out=tmp/r91/digest_recheck
mkdir "$out"
cp tmp/r91/rev4/{SourceExits,Body,Terminal}.lean tmp/r91final/{Clean,More,TextCore,Translation}.lean "$out/"
(
cd "$out"
sha256sum -c <<'PINS'
d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac  SourceExits.lean
ec78dc55bf6d0bf16b24b5937f48d0f7409347f75eea5cb8668aa32bbf05faef  Body.lean
f6c91c2f4341d97fbcf58328b2e3b01f521841544050b221908c459b160febc5  Terminal.lean
8920b306ee7818f5f88e75640be901f6c7f1cc2d2ffd44c2381bfb95eaeb4989  Clean.lean
55b12e5a49fe9ab4e751db3d626dbe09722ef47ce2d4a898360cecfa26fa6a51  More.lean
36f93597d240a0ba4d1be6106d33237216a48194f4c0d25102a3e80a97399282  TextCore.lean
bd19a5adbafc02690a77468d16f267cdacd50259aaa8232df18a1766e2eb4ec8  Translation.lean
PINS
export LEAN_PATH=$PWD
for m in SourceExits Body Terminal Clean More TextCore Translation; do
  lean -DmaxHeartbeats=1800000 -o "$m.olean" "$m.lean"
done
)
ruby "$d/effective.rb" tmp/r91/rest2 "$out/effective"
LEAN_PATH=$PWD/$out ruby "$d/fingerprint.rb" tmp/r91/tx8 verification/targets/writebook tmp/r91/rest2 "$out/report" "$out/effective" rest2
