set -eu
cd "$(dirname "$0")"
bash run v11 test/scope_bodies_test.rb
ruby -Iv11/lib scope.rb
FIX=1 ruby -Iv11/lib reflect.rb
bash run h10 test/plain_literal_shadow_test.rb
bash run h10 test/plain_shadow_test.rb
for f in input memo forward break;do bash run main "../$f.rb";done
ruby patch.rb
bash run trial ../break.rb
ruby origin.rb
(cd ../lean;lean -o SourceExits.olean SourceExits.lean;LEAN_PATH=. lean -o Body.olean Body.lean)
LEAN_PATH=../lean lean Block.lean
ruby delta.rb
