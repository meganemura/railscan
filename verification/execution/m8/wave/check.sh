set -eu
cd "$(dirname "$0")"
ruby -Imain/lib gate.rb
bash run main test/plain_shadow_test.rb
bash run f3 test/parent_lookup_test.rb
bash run memo test/results_test.rb -n /integer_memo/
ruby permit.rb
ruby callback.rb
for d in main loops trial;do bash run "$d" ../loop.rb;done
bash run memo ../memo.rb
for f in probe variant;do bash run main "../$f.rb";done
(cd ../lean;lean -o SourceExits.olean SourceExits.lean;LEAN_PATH=. lean -o Body.olean Body.lean)
LEAN_PATH=../lean lean Exit.lean
ruby delta.rb
bash run forward ../forward.rb
