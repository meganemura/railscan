#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
export LEAN_PATH=$(mktemp -d)
for mod in SourceExits Body Terminal Translation LastEach TailExit CountTail CountLocal CountFailure Clean More Reassigned CountAction; do
  lean -DmaxHeartbeats=3000000 -o "$LEAN_PATH/$mod.olean" "$mod.lean"
done
ruby count_sites.rb "$@"
