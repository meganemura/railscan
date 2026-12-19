#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
r=$1
out=$2
export GEM_PATH="$(realpath "$r")/kwtools:$(gem env gempath)" PATH="$(realpath "$r")/kwtools/bin:$PATH"
ruby "$d/tag_buffer_probe.rb" verification/targets/writebook "$r/edSrc" "$r/tagbuf2"
ruby "$d/tag_consumer.rb" "$r/tagbuf2" "$r/kw032/split" "$out"
ruby "$d/tag_exit.rb" "$r" "$r/tagbuf2" "$out" "$out/exits.json"
sed '/^def main /,$d' "$d/TagBuffer.lean" >"$out/TagBuffer.lean"
(cd "$out"; lean -o TagBuffer.olean TagBuffer.lean)
LEAN_PATH="$out" lean --run "$d/TagExit.lean" "$out/exits.json"
sha256sum "$out"/{results,exits}.json
