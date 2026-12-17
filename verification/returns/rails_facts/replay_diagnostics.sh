#!/usr/bin/env bash
# Run in the repository. Inputs are source, extracted full artifact, derived directory and a new work directory.
set -euo pipefail
f=verification/returns/rails_facts
app=$(realpath "$1")
saved=$(realpath "$2")
derived=$(realpath "$3")
mkdir "$4"
out=$(realpath "$4")
mkdir "$out/input"
tar -xzf "$saved/sig-sigfactory.tar.gz" -C "$out/input"
ruby -rjson -e 'puts JSON.generate(JSON.parse(File.read(ARGV.first)).fetch("libraries").fetch("loaded"))' "$saved/facts.json" >"$out/input/libs.json"
sig="$out/input/sig/sigfactory"
unset WITHDRAW SCOPE_INPUTS BEFORE_COLUMN
SCOPE_INPUTS=1 ruby "$f/overlay.rb" "$sig" "$derived" "$out/trial"
pairs=()
for checker in scarp steep; do
  for stage in base trial; do
    opts=()
    if [[ $stage == trial ]]; then opts+=("$out/trial/conditional"); fi
    bundle exec ruby -Ilib "$f/measure.rb" "$checker" "$app" "$sig" "$out/$checker-$stage.json" "${opts[@]}"
  done
  ruby "$f/diagnostic_delta.rb" "$out/$checker-base.json" "$out/$checker-trial.json" "$out/$checker-initial.json"
  pairs+=("$out/$checker-base.json" "$out/$checker-trial.json")
done
for mode in 0 1; do
  BEFORE_COLUMN=$mode ruby "$f/withdraw.rb" "$app" "$out/trial/comparison.json" "$out/hold-$mode.json" "${pairs[@]}"
done
ruby -rjson -e 'a,b=ARGV.map { JSON.parse(File.read(_1)).fetch("held") }; puts JSON.generate({held:a & b})' "$out"/hold-{0,1}.json >"$out/withdrawn.json"
WITHDRAW="$out/withdrawn.json" SCOPE_INPUTS=1 ruby "$f/overlay.rb" "$sig" "$derived" "$out/revised"
for checker in scarp steep; do
  bundle exec ruby -Ilib "$f/measure.rb" "$checker" "$app" "$sig" "$out/$checker-revised.json" "$out/revised/conditional"
  ruby "$f/diagnostic_delta.rb" "$out/$checker-base.json" "$out/$checker-revised.json" "$out/$checker-final.json"
done
ruby "$f/check_comparison.rb" "$out"
