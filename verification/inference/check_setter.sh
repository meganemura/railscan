#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
g=$1
out=$2
bundle exec ruby "$dir/${3:-check_setter.rb}" "$out"
modes=(before after)
if [[ -f "$out/generic.rbs" ]]; then modes+=(generic); fi
for c in scarp steep;do
  for m in "${modes[@]}";do
    SIGFACTORY_CHECKER=$c bundle exec ruby -Ilib "$dir/fold_check.rb" "$g/overlay" "$g/$c-after/4/sig" "$out/$m.rbs" "$out/probe.rb" >"$out/$c-$m.json"
  done
done
