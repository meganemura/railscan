set -eu
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
ruby "$here/writes.rb" "$2" "$3" "$4" "$5" "$LEAN_PATH/cache.json" "$LEAN_PATH/branches.json" > "$LEAN_PATH/writes.json"
lean --run "$here/Writes.lean" "$LEAN_PATH/writes.json"
lean "$here/Cache.lean"
lean --run "$here/Branch.lean" "$LEAN_PATH/branches.json"
