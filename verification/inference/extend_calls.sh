#!/usr/bin/env bash
# Isolated 1523 replay_all output and 1522 compare_domains output.
set -euo pipefail
flow=$(dirname "$(realpath "$0")")
peer=$(realpath "${1:?peer output}")
base=$(realpath "${2:?comparison output}")
out=$(realpath -m "${3:?fresh output}")
mkdir "$out"
root=$(head -1 "$peer/setup.log")
bundle exec ruby "$flow/factory_domains.rb" "$root" "$base/fields/fields.json" "$base/proposed/sig" "$out/factory"
bundle exec ruby "$flow/normalizer_domains.rb" "$root" "$out/factory/sig" "$out/norm"
bundle exec ruby "$flow/route_domains.rb" "$root" "$out/norm/sig" "$out/route"
bundle exec ruby "$flow/association_domains.rb" "$root" "$out/route/sig" "$out/association"
bundle exec ruby "$flow/api_domains.rb" "$root" "$out/association/sig" "$out/api"
bundle exec ruby "$flow/context_domains.rb" "$root" "$out/api/sig" "$out/contexts"
bundle exec ruby "$flow/slot_matrix.rb" "$root" "$out/slots.json" "$base/ref/sig" "$peer/all/sig/sigfactory" "$out/contexts/sig"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$flow/flow_audit.rb" "$root" "$out/$checker.json" "$root/sig/sigfactory" "$base/ref/sig" "$out/contexts/sig"
done
bundle exec ruby "$flow/check_calls.rb" "$out"
