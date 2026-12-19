set -euo pipefail
# root, wb.rb output, 1528/9681f06e, 1522/3a3c721d, 1526/d6bd093b, new directory
d=$(dirname "$0")
mkdir "$6"
ruby "$d/wb_slots.rb" "$1" "$2" "$6/research.tsv"
ruby "$d/wb_project.rb" "$3" "$6/research.tsv" "$6/projection.json"
lean --run "$d/Projection.lean" "$6/projection.json"
ruby "$d/wb_overlap.rb" "$6/projection.json" "$4" "$5" "$6/overlap.json"
