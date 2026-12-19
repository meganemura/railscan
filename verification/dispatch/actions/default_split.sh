set -eu
d=$(cd "$(dirname "$0")" && pwd)
app=$1 saved=$2 prior=$3 ledger=$4 dest=$5
ruby "$d/default_split.rb" "$app" "$saved" "$prior" "$ledger" "$dest"
for variant in first second both literal; do
  bash "$d/offline.sh" "$app" "$saved" "$dest/$variant" "$dest/$variant-check"
  ruby "$d/offline_diff.rb" "$dest/$variant-check"
done
