set -eu
cd "$(dirname "$0")"
mkdir -p data/lb data/wb
for spec in lb:lobsters/lobsters:264d5897 wb:basecamp/writebook:45422f2;do
 IFS=: read -r id repo sha <<<"$spec"
 test -f "data/$id.tar.gz" || curl -fsSL "https://codeload.github.com/$repo/tar.gz/$sha" -o "data/$id.tar.gz"
done
sha256sum -c archives.sha256
for id in lb wb;do
 tar -tzf data/$id.tar.gz | grep -E '^[^/]+/(app|lib|spec|test)/.*\.rb$' >data/$id.files
 tar -xzf data/$id.tar.gz -C data/$id --strip-components=1 -T data/$id.files
done
export SIGFACTORY_RESPOND_TO=1 SIGFACTORY_TEST_SELF=1
ruby -Iflags/lib screen.rb 2>data/sites.log
ruby -Iflags/lib test_self.rb
