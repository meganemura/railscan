#!/usr/bin/env bash
# Run from the isolated implementation archive. Inputs are the output of
# 1523/cd751212 replay_all.sh, and a fresh directory for derived evidence.
set -euo pipefail
flow=$(dirname "$(realpath "$0")")
peer=$(realpath "${1:?replay_all output}")
out=$(realpath -m "${2:?fresh output}")
mkdir "$out"
root=$(head -1 "$peer/setup.log")
export CABLE="$peer/cable.json" AGGREGATES="$peer/local/dsl.json" EXPORTS="$peer/local/exports.json"
NO_GUARDS=1 bundle exec ruby "$flow/block_domains.rb" "$root" "$peer/peer/sig" "$out/previous"
bundle exec ruby "$flow/field_domains.rb" "$root" "$out/previous/sig" "$out/ref"
bundle exec ruby "$flow/block_domains.rb" "$root" "$peer/peer/sig" "$out/guard"
bundle exec ruby "$flow/field_domains.rb" "$root" "$out/guard/sig" "$out/fields"
bundle exec ruby "$flow/downstream.rb" "$root" "$out/fields/sig" "$peer/local/attributes.json" "$out/proposed"
dirs=("$out/ref/sig" "$peer/all/sig/sigfactory" "$out/proposed/sig")
bundle exec ruby "$flow/slot_matrix.rb" "$root" "$out/slots.json" "${dirs[@]}"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$flow/flow_audit.rb" "$root" "$out/$checker.json" "$root/sig/sigfactory" "${dirs[@]}"
done
bundle exec ruby "$flow/check_domains.rb" "$out"
