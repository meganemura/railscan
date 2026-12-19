#!/usr/bin/env bash
# Private differential experiment only. Neither installed checker is edited.
set -euo pipefail
src=$(realpath "${1:?Scarp source checkout}")
out=$(realpath -m "${2:?new output directory}")
d=$(dirname "$(realpath "$0")")
mkdir "$out"
mkdir "$out/src"
cp -r "$src"/{Cargo.lock,Cargo.toml,src} "$out/src/"
ruby "$d/consumed_splat.rb" "$(bundle show steep)" "$src" "$out/trial"
ruby "$d/consumed_splat_fixture.rb" "$out/fixture"
export SCARP_RBS_DIR=$(bundle show rbs)
export CARGO_TARGET_DIR="${REPLAY_CACHE:-$out/src/target}" CARGO_PROFILE_DEV_DEBUG=0 CARGO_INCREMENTAL=0
for mode in before after; do
  opts=()
  if [[ $mode == after ]]; then
    cp "$out/trial/send_args.rs" "$out/src/src/type_inference/send_args.rs"
    opts=("-I$out/trial")
  fi
  (cd "$out/src" && cargo build --offline --locked --quiet)
  (cd "$out/fixture" && "$CARGO_TARGET_DIR/debug/scarp" check --format=json --calls --results --output="scarp-$mode.json") || test "$?" -eq 1
  bundle exec ruby "${opts[@]}" -rsigfactory -rjson -e '
    path,mode=ARGV
    calls=Sigfactory::Project.new(path).call_files(["sample.rb"])
    File.write(path+"/steep-"+mode+".json",JSON.generate(files:calls))' "$out/fixture" "$mode"
done
ruby "$d/consumed_splat_check.rb" "$out/fixture"
