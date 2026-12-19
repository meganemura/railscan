#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
g=$1
out=$2
bundle exec ruby "$dir/check_choice.rb" "$out"
sed -e 's/\[Left, Right\] (::Integer,/[Flag < ::Integer, Left, Right] (Flag,/' -e 's/\[Left, Right\] (nil | false,/[Flag < (nil | false), Left, Right] (Flag,/' "$out/over.rbs" >"$out/bound.rbs"
sed -e 's/(untyped, Left,/(top, Left,/' -e 's/both: (untyped)/both: (top)/' -e 's/(untyped, Input)/(top, Input)/' "$out/partial.rbs" >"$out/top.rbs"
for c in scarp steep; do
  for mode in bound top before; do
    SIGFACTORY_CHECKER=$c bundle exec ruby -Ilib "$dir/fold_check.rb" "$g/overlay" "$g/$c-after/4/sig" "$out/$mode.rbs" "$out/probe.rb" >"$out/$c-$mode.json"
  done
done
bundle exec ruby "$dir/choice_bound_compare.rb" "$out"
