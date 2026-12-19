#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
test ! -e "$o"
for part in lb_readers handles reader_paths reader_calls reader_flow reader_parser reader_cuts reader_roots reader_frame value_coverage reader_output; do
  echo "Running $part"
  bash "$d/$part.sh" "$o" "$2"
done
sha256sum "$o"/{roots20.rbs,decoded20.json,roots.json,manifest_roots.json,frame_source.json}
