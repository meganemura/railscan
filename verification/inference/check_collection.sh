#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
g=$(realpath "$1")
out="$g/$2"
(cd "$g/source"; COLLECTION_OUT="$out" RAILS_ENV=development bundle exec ruby bin/rails runner "$dir/collection_cycle_test.rb")
cat "$out/after.rbs" >"$out/literal.rbs"
bundle exec ruby "$dir/negative_count.rb" "$out/models.rb" >>"$out/literal.rbs"
for checker in scarp steep;do
  for mode in before after literal;do
    SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/fold_check.rb" "$g/overlay" "$g/$checker-after/4/sig" "$out/$mode.rbs" "$out/models.rb" >"$out/$checker-$mode.json"
  done
done
