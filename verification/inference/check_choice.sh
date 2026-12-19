#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
g=$1
out=$2
bash "$dir/check_setter.sh" "$g" "$out" check_choice.rb
bundle exec ruby "$dir/choice_compare.rb" "$out"
for mode in over partial; do
  mkdir "$out/$mode"
  for c in scarp steep; do
    cp "$out/$c-before.json" "$out/$mode/"
    SIGFACTORY_CHECKER=$c bundle exec ruby -Ilib "$dir/fold_check.rb" "$g/overlay" "$g/$c-after/4/sig" "$out/$mode.rbs" "$out/probe.rb" >"$out/$mode/$c-after.json"
  done
  bundle exec ruby "$dir/choice_compare.rb" "$out/$mode" "$mode"
done
