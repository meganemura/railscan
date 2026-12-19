set -eu
cd "$(dirname "$0")"
ruby -Ilib gate.rb
ruby -Ilib ../audit/literal_exit.rb
ruby -Imain/lib d2.rb
bash run main ../hash.rb
bash run main test/reassigned_test.rb
(cd ../lean;lean -o SourceExits.olean SourceExits.lean;LEAN_PATH=. lean -o Body.olean Body.lean)
LEAN_PATH=../lean lean HashExit.lean
ruby delta.rb
