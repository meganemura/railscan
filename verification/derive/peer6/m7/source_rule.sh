#!/usr/bin/env bash
set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
(
 cd "$1"
 echo "cf02542428f7565ad4bc82642ca63ae0944318a7acd094191f0ca37c17ddd0df  Translation.lean" | sha256sum -c
 lean -o Translation.olean Translation.lean
 sed '/^def main/,$d' "$here/Layers.lean" >LayerCore.lean
 lean -o LayerCore.olean LayerCore.lean
)
ruby "$here/source_rule.rb" "${@:2}"
