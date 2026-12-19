#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
ruby -rjson -rdigest -e '
dir=ARGV.first
src="#{dir}/parser.json"
raise unless Digest::SHA256.file(src).hexdigest=="7c2486d8190ceb9c1ca9f74f0d508c93ba3af56ce857017fd7b2d1f91ab33560"
deps=JSON.load_file(src).flat_map{|f|f["writes"].filter_map{|w|w["index"]}}.uniq.sort
raise unless deps==[346,566,600,601,717,824,826,846,850,853]
a=JSON.load_file("#{dir}/slots.json")
File.write("#{dir}/isolated.json",JSON.generate(a.each_index.map{|i|deps.include?(i) ? a.fetch(i) : nil}))
' "$o"
lean --run "$d/ReaderCuts.lean" "$o"
lean --run "$d/LbReaders.lean" "$o/parser.json" "$o/isolated.json" "$o/isolated.rbs" normal closed
cmp "$o/parser.rbs" "$o/isolated.rbs"
