set -euo pipefail
d=$(dirname "$0")
ruby "$d/wb_subset.rb" "$@"
ruby "$d/wb_projection_check.rb" "$@"
lean --run "$d/Projection.lean" "$3/projection.json"
