set -eu
d=$(cd "$(dirname "$0")" && pwd)
p=tmp/check1764
g=$p/sig/sigfactory
a=$g/authentication/token_lookup.rbs
b=$g/oauth/client_metadata_document.rbs
src=tmp/sc1755/src/construction/synthesize.rs
out=$PWD/${1:?relative directory}
mkdir "$out"
ruby "$d/wb_cache_states.rb" "$p" "$g" "$out/cache"
bundle exec ruby "$d/wb_endpoint_inputs.rb" verification/targets/writebook tmp/wb194/full "$g" "$out/input"
cp "$src" "$out/original.rs"
cp "$a" "$out/a"
cp "$b" "$out/b"
cp "$g/surfguard.rbs" "$out/producer"
cp "$g/oauth/authorization_code.rbs" "$out/keywords"
build() { (cd tmp/sc1755 && CARGO_PROFILE_DEV_DEBUG=0 CARGO_INCREMENTAL=0 cargo build --offline --locked); }
restore() {
  cp "$out/original.rs" "$src"
  cp "$out/a" "$a"
  cp "$out/b" "$b"
  cp "$out/producer" "$g/surfguard.rbs"
  cp "$out/keywords" "$g/oauth/authorization_code.rbs"
  build
}
trap restore EXIT
if test "${KEYWORD_PATHS:-0}" = 1; then
  bundle exec ruby "$d/wb_keyword_paths.rb" verification/targets/writebook tmp/wb194/full "$g" "$out/keyword.rbs"
  cp "$out/keyword.rbs" "$g/oauth/authorization_code.rbs"
fi
if test -n "${2:-}"; then
  export EXIT_LEDGER="$out/exit.json" TERMINAL_EXIT=1
  test "$(sha256sum "$out/producer" | cut -d" " -f1)" = 6f7f1457f0f8a9c7fa1f06260e090d51022c36e9ec63eb9e4d7407b02a8309c9
  ruby "$d/wb_last_exit.rb" verification/targets/writebook "$g" "$2" "$out/last.json"
  ruby "$d/wb_exit_join.rb" verification/targets/writebook "$g" "$2" "$out/last.json" "$p/site1931.json" tmp/steep1989.json "$EXIT_LEDGER"
  sed -i "/def resolve_public_ips:/s/ -> untyped$/ -> ::Array[::String]/" "$g/surfguard.rbs"
  sed -i "/def public_addresses:/s/ -> untyped$/ -> ::Array[::String]/" "$out"/input/{mixed,live,fixture}.rbs
fi
ruby "$d/wb_combined_guard.rb" "$p" "$src"
build
cp "$out/cache.rbs" "$a"
export EXPECT_SINGLE=tmp/locked1665/strong_parameters.rb CACHE_GUARD=1 ENDPOINT=all WITH_ENDPOINT=1
export SCARP_RBS_DIR=$(bundle show rbs)
for mode in mixed live fixture; do
  cp "$out/input/$mode.rbs" "$b"
  if test "$mode" = mixed; then
    FULL_TREE=1 bundle exec ruby -r./tmp/c943/sig_count "$d/wb_slots.rb" tmp/wb194/full tmp/count448.json "$out/count" "$g"
  fi
  (cd "$p" && ../sc1755/target/debug/scarp check --format=json --calls --results --output="$out/$mode.s.json") || test $? = 1
  bundle exec ruby "$d/wb_cache_steep.rb" "$p" "$p/site1931.json" "$out/$mode.r.json"
  ruby "$d/span_delta.rb" "$p/site1931.json" "$out/$mode.s.json" "$out/d$mode.s.json"
  ruby "$d/span_delta.rb" tmp/steep1989.json "$out/$mode.r.json" "$out/d$mode.r.json"
done
ruby "$d/wb_endpoint_join.rb" "$p" "$out/join.json" "$out"/{mixed,live,fixture}.{s,r}.json
