set -euo pipefail
here=$(realpath "$(dirname "$0")")
mkdir "$5"
export LEAN_PATH=$(realpath "$5")
cp "$1"/{SourceExits,Body,Terminal,Clean,More}.lean "$5/"
cp "$2" "$5/rows.json"
cp "$3" "$5/s4.tsv"
cp "$4" "$5/lines.json"
cp "$6" "$5/writes.json"
cd "$5"
sha256sum -c <<'HASH'
d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac  SourceExits.lean
c873127b24f5af98deee5ed39eab6c1d8f2994a9ab21de90d1b88914a4d83869  Body.lean
f6c91c2f4341d97fbcf58328b2e3b01f521841544050b221908c459b160febc5  Terminal.lean
8920b306ee7818f5f88e75640be901f6c7f1cc2d2ffd44c2381bfb95eaeb4989  Clean.lean
55b12e5a49fe9ab4e751db3d626dbe09722ef47ce2d4a898360cecfa26fa6a51  More.lean
1ba600d21bfacf7c9211ec541eccf3325f13bcb97f90c93b3ab53bf0b218d636  writes.json
HASH
for name in SourceExits Body Terminal Clean More; do
  lean -DmaxHeartbeats=3000000 -o "$name.olean" "$name.lean"
done
ruby "$here/text_lb.rb" rows.json s4.tsv lines.json > textlb.json
lean --run "$here/Text.lean" textlb.json | tee lb.log
lean --run "$here/Text.lean" writes.json | tee wb.log
test "$(tail -1 lb.log)" = '[338,523,915,968,988,1012,1014,1037,1169]'
test "$(tail -1 wb.log)" = '[343,449,566,624,746,806,855]'
