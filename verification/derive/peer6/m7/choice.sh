set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
cd "$1"
for f in lb writes; do
  lean --run "$here/Choice.lean" "$f.json" | tee "$f.choice"
done
test "$(tail -1 lb.choice)" = '[18,166,237,260,276,417,470,471,472,576,585,591,726,874,875,1332]'
test "$(tail -1 writes.choice)" = '[44,45,46,75,82,85,114,118,119,125,152,153,180,201,327,513,612,620,621,638,639,792,866,879,884,935,942]'
