#!/usr/bin/env bash
# Run from research root with SCARP, SCARP_RBS_DIR and RAILS_GEMS set.
set -eu
d=verification/dispatch/actions/h12
root=$1
base=$2
out=$3
mkdir "$out"
cp -R "$root/app" "$root/sig" "$root/Steepfile" "$out/"
out=$(realpath "$out")
check() {
  (cd "$out" && "$SCARP" check --format=json --results --calls --with-fixes --output="$out/$1.json") || test $? = 1
  test -s "$out/$1.json"
}
unset VIEW_ONLY SHADOW HOLD
GEM_PATH="$RAILS_GEMS" ruby "$d/view_probe.rb" "$root" >"$out/host.json"
GEM_PATH="$RAILS_GEMS" ruby "$d/mime_probe.rb" >"$out/mimehost.json"
INTERFACE=1 bundle exec ruby "$d/view.rb" "$root" "$out/host.json" "$out"
for key in json active;do
  HOLD="$key" bundle exec ruby "$d/mime.rb" "$root" "$out/mimehost.json" "$out" "$base"
  cp "$out/mime.json" "$out/$key-proof.json"
  check "$key"
  ruby "$d/mime_check.rb" "$out/mime.json" "$out/$key.json"
  ruby "$d/audit.rb" "$base" "$out/$key.json" "$out/$key-audit.json"
done
bundle exec ruby "$d/mime_index.rb" "$root" "$out/active.json" "$out"
check final
ruby "$d/audit.rb" "$base" "$out/final.json" "$out/final-audit.json"
