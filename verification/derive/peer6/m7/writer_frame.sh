#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
ruby "$d/writer_frame.rb" "$o"
lean --run "$d/BoundedWriter.lean" "$o/bounded.json"
sed '/^def main /,$d' "$d/BoundedWriter.lean" >"$o/BoundedWriter.lean"
(cd "$o"; lean -o BoundedWriter.olean BoundedWriter.lean)
lean --run "$d/WriterFrame.lean" "$o/frame.json"
for f in bounded frame; do rbs -I "$o/$f.rbs" validate; done
sha256sum "$o"/{bounded,frame}.{rbs,json}
