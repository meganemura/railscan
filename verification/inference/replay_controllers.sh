#!/usr/bin/env bash
# Isolated generated app (app, Steepfile, sig/sigfactory, .sigfactory/facts.json), new directory
set -eu
dir=$(dirname "$(realpath "$0")")
root=$(realpath "$1")
mkdir "$2"
out=$(realpath "$2")
export TUPLE_COLUMNS=1 COLUMN_READ=1 COLUMN_HELPERS=1 PAGE_STORAGE=hold
for checker in scarp steep;do
  for mode in control controllers;do
    bash "$dir/delivery_run.sh" "$root" "$checker" "$mode" "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
  latest=$(find "$out/$checker-controllers" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-control/0/sig" "$latest/sig" >"$out/$checker-pos.json"
done
ruby "$dir/delivery_audit.rb" "$out" control controllers "$out/audit.json"
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
