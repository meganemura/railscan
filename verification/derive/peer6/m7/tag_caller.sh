#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
r=$1
o=$2
export LEAN_PATH="$o"
args=(verification/targets/writebook "$r/edSrc" "$r/tagbuf2" "$o")
ruby "$d/tag_control.rb" "${args[@]}"
sed '/^def main /,$d' "$d/TagControl.lean" > "$o/TagControl.lean"
(cd "$o";LEAN_PATH=. lean -o TagControl.olean TagControl.lean)
lean --run "$d/TagCaller.lean" "$o/body.json" "$o/probe.rbs"
ruby "$d/tag_caller.rb" "${args[@]}"
rbs -I "$o/probe.rbs" -I "$r/kw032/split/sig/sample.rbs" validate
sha256sum "$o/probe.rbs"
