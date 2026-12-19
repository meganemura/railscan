#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
app=verification/targets/writebook
r=$1
out=$2
ruby "$d/tag_buffer.rb" "$app" "$r/edSrc" "$r/kwbranch7" "$out"
ruby "$d/tag_buffer_probe.rb" "$app" "$r/edSrc" "$out"
lean --run "$d/TagBuffer.lean" "$out/links.json" "$out/attrs.json"
bash "$d/route_validate.sh" "$r/envelope1" "$out"
sha256sum "$out"/{certificate,links,attrs}.json
