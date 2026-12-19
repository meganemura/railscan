# Only on the frozen private checker scratch. Never edit a target.
set -eu
p=tmp/check1764
g=$p/sig/sigfactory
tree=$1
out=$PWD/$2
mkdir "$out"
(cd "$tree" && find . -type f) > "$out/files"
tar -C "$g" -cf "$out/base.tar" -T "$out/files"
trap 'tar -C "$g" -xf "$out/base.tar"' EXIT
cp -r "$tree/." "$g/"
export EXPECT_SINGLE=tmp/locked1665/strong_parameters.rb
export SCARP_RBS_DIR=$(bundle show rbs)
(cd "$p" && ../sc1755/target/debug/scarp check --format=json --calls --results --output="$out/scarp.json") || test $? = 1
test -s "$out/scarp.json"
