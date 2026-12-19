# Private scratch workspace only. Use an unused result directory.
set -eu
d=$(cd "$(dirname "$0")" && pwd)
p=tmp/check1764
g=$p/sig/sigfactory
f=$g/authentication/token_lookup.rbs
src=tmp/sc1755/src/construction/synthesize.rs
out=$PWD/${1:?relative result directory}
mkdir "$out"
ruby "$d/cache_reentry_probe.rb"
ruby "$d/wb_cache_states.rb" "$p" "$g" "$out/state.json"
cp "$f" "$out/original.rbs"
cp "$src" "$out/original.rs"
build() { (cd tmp/sc1755 && CARGO_PROFILE_DEV_DEBUG=0 CARGO_INCREMENTAL=0 cargo build --offline --locked); }
restore() {
  cp "$out/original.rbs" "$f"
  cp "$out/original.rs" "$src"
  build
}
trap restore EXIT
ruby "$d/wb_cache_guard.rb" "$p" "$src"
build
cp "$out/state.json.rbs" "$f"
export EXPECT_SINGLE=tmp/locked1665/strong_parameters.rb
export SCARP_RBS_DIR=$(bundle show rbs)
for i in 0 1; do
  export CACHE_GUARD=$i
  (cd "$p" && ../sc1755/target/debug/scarp check --format=json --calls --results --output="$out/s$i.json") || test $? = 1
  if test "$i" = 1; then
    bundle exec ruby "$d/wb_cache_steep.rb" "$p" "$p/site1931.json" "$out/r$i.json"
  else
    bundle exec ruby -rsigfactory -rjson -e 'path,base,out=ARGV;fs=JSON.parse(File.read(base))["files"].select{|f|f["kind"]=="ruby"}.map{|f|f["path"]};project=Sigfactory::Project.new(path);rows=project.call_files(fs);File.write(out,JSON.generate(files:rows,failed:project.failed))' "$p" "$p/site1931.json" "$out/r$i.json"
  fi
  ruby "$d/span_delta.rb" "$p/site1931.json" "$out/s$i.json" "$out/ds$i.json"
  ruby "$d/span_delta.rb" tmp/steep1989.json "$out/r$i.json" "$out/dr$i.json"
done
ruby "$d/wb_cache_compare.rb" "$out/results.json" "$out"/{ds0,dr0,ds1,dr1,s1,r1}.json
FULL_TREE=1 bundle exec ruby -r./tmp/c943/sig_count "$d/wb_slots.rb" tmp/wb194/full tmp/count448.json "$out/count" "$g"
