#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p ../../tmp
export LEAN_PATH=$(mktemp -d "$PWD/../../tmp/reader.XXXXXX")
lean -o "$LEAN_PATH/SourceExits.olean" SourceExits.lean
lean -o "$LEAN_PATH/RubyEval.olean" RubyEval.lean
lean -o "$LEAN_PATH/Bridge.olean" Bridge.lean
lean Kernel.lean
ruby bridge.rb "$@"
