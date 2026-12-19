set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
cp -r main/. "$tmp"
here=$PWD
cd "$tmp"
for p in p0 p1;do
 git apply --check "$here/$p"
 git apply "$here/$p"
 rbs-inline --output="regen-$p" lib
 cmp "regen-$p/sigfactory/project.rbs" "$here/regenerated.rbs"
done
cmp lib/sigfactory/project.rb "$here/recover/lib/sigfactory/project.rb"
