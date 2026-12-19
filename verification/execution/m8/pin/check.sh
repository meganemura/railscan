set -eu
cd "$(dirname "$0")"
bash run main test/assigned_test.rb
bash run main test/scope_bodies_test.rb
ruby -rbundler -Ifix:main/test main/test/scope_bodies_test.rb
ruby -Imain/lib scope.rb
FIX=1 ruby -Ifix scope.rb
ruby -Imain/lib reflect.rb
FIX=1 ruby -Ifix reflect.rb
ruby -Imain/lib group.rb
bash run main ../literal.rb
bash run p27 test/attribute_writer_test.rb
bash run p28 test/direct_send_test.rb
bash run combined ../input.rb
for f in input forward memo; do bash run call "../$f.rb";done
lean Args.lean
ruby delta.rb
