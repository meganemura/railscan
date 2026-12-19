set -eu
t=$(mktemp -d)
mkdir -p "$t/lib/sigfactory"
cp src/* "$t/lib/sigfactory/"
for p in H5 H5-forward H5-typed W2-literal; do
  (cd "$t";git apply --include='lib/*' --include='test/typed_overload_test.rb' "$OLDPWD/patches/$p")
done
ruby -I"$t/lib" follow.rb
echo 'require "minitest/autorun";require "steep";require "tmpdir"' > "$t/test/test_helper.rb"
ruby -I"$t/lib:$t/test" "$t/test/typed_overload_test.rb"
