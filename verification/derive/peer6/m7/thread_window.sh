#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
bash "$d/thread_size.sh" "$o"
lean --run "$d/ThreadWindow.lean" "$o"
ruby "$d/thread_window.rb" "$o"
rbs -I "$o/thread_window.rbs" validate
sha256sum "$o/thread_window.rbs"
sed '/^def main /,$d' "$d/ThreadWindow.lean" >"$o/ThreadWindow.lean"
(cd "$o"; lean -o ThreadWindow.olean ThreadWindow.lean)
ruby "$d/thread_partition.rb" "$o/partitions.json"
LEAN_PATH="$o" lean --run "$d/ThreadPartition.lean" "$o/partitions.json"
sha256sum "$o/partitions.json"
