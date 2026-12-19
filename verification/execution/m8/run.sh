set -euo pipefail
export LEAN_PATH=lean:.
while read -r path hash; do test "$(git hash-object "src/$path")" = "$hash"; done <blobs.tsv
awk '{print $4 "  patches/" $1}' patch.tsv | sha256sum -c -
if test -e test; then test -f test/.generated || { echo "unmanaged test directory" >&2; exit 1; }; mv test "$(mktemp -d)/previous"; fi
mkdir -p test/lib/sigfactory
touch test/.generated
cp src/* test/lib/sigfactory/
(
 cd test
 for p in D0v2 W1 D2 W2 W3; do git apply --include='lib/*' ../patches/$p; done
 for p in D1 D3; do git apply --include=lib/sigfactory/parameters.rb ../patches/$p; done
 git apply --include=lib/sigfactory/keyword_record.rb ../patches/D4
)
ruby gates.rb
(cd test && git apply --include='lib/*' ../patches/W2-fix)
ruby extra.rb
(cd test && git apply --include="lib/*" ../patches/H5)
ruby h5.rb
bash follow.sh
ruby state.rb
ruby exits.rb
ruby dynamic.rb src/parameters
ruby dynamic.rb test/lib/sigfactory/parameters
ruby overload.rb
ruby flow.rb
ruby sweep.rb
ruby runtime.rb
ruby ledger.rb
ruby risks.rb
ruby finish.rb
ruby bodies.rb
ruby delta.rb "${1:-baseline/fd208876.json}"
for file in models/*contracts*lean; do lean "$file"; done
for file in SourceExits Body; do lean -o lean/$file.olean lean/$file.lean; done
lean -o Audit.olean Audit.lean
lean Rows.lean
