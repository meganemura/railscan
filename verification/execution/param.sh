#!/bin/bash
set -eu
file=$(realpath "$1")
test "$(sha256sum "$file" | cut -d' ' -f1)" = 821cdead4bec07fc9af03a237b650f1f7092cae4c9c0882575a8b766ac124e6c
cd "$(dirname "$0")"
export LEAN_PATH=$(mktemp -d)
for f in SourceExits Body RecordHeap; do lean -o "$LEAN_PATH/$f.olean" "$f.lean"; done
lean -DmaxHeartbeats=1200000 -R "$(dirname "$file")" -o "$LEAN_PATH/Param.olean" "$file"
lean ParamConnection.lean
