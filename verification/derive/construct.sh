#!/usr/bin/env bash
# Original shop, annotated DSL copy, open parents sig, main, flow_audit.rb, fresh output
set -euo pipefail
f=$(cd "$(dirname "$0")" && pwd)
focus=$(realpath "$2")
main=$(realpath "$4")
audit=$(realpath "$5")
mkdir "$6"
d=$(realpath "$6")
lean "$f/Constructor.lean"
ruby "$f/construct_probe.rb" "$1" "$3" "$d/oracle"
ruby "$f/construct_direct.rb" "$1" "$d/oracle"
(
  cd "$main"
  unset NOTED
  for reader in scarp steep; do
    export SIGFACTORY_CHECKER=$reader
    for kind in oracle real direct; do
      root="$d/oracle"
      views=("$d/oracle/keep" "$d/oracle/drop")
      if [[ $kind == real ]]; then root=$focus; fi
      if [[ $kind == direct ]]; then views=("$d/oracle/direct"); fi
      bundle exec ruby -Ilib "$audit" "$root" "$d/$reader-$kind.json" "${views[@]}"
    done
  done
)
ruby "$f/construct_check.rb" "$d" >"$d/result.json"
