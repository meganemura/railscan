#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
pkg=$2
app=verification/targets/lobsters
export LEAN_PATH="$PWD/$o"
echo "d45130695d39b43d7e6a91f4d2ec66b388a8d822bae38de9b4de9a5fbde1f606  $pkg" |sha256sum -c -
gem unpack "$pkg" --target "$o/pkg"
ruby "$d/reader_parser.rb" "$app" "$o"
lean --run "$d/LbReaders.lean" "$o/parser.json" "$o/slots.json" "$o/parser.rbs" normal closed
lean --run "$d/PathSemantics.lean" "$o/parser.json" "$o/slots.json" |tee "$o/semantic_parser.log"
test "$(grep -c '^::' "$o/semantic_parser.log")" = 16
ruby -I"$o/pkg/parslet-2.0.0/lib" "$d/reader_parser.rb" "$app" "$o" check
