#!/usr/bin/env bash
# $1 contains phase1, wbfacts.json, rails, rev4 and loofah-2.25.3.gem.
set -euo pipefail
d=$(dirname "$0")
r=$1
out=$2
w=verification/targets/writebook
mkdir "$out"
echo "545f14eef0cc2a7de80df560530d593232b7c07e515c5c4e37532d9cb5b0185c  $r/loofah-2.25.3.gem" | sha256sum -c -
ruby -rfileutils -rrubygems/package -e 'Gem::Package.new(ARGV.first).extract_files(ARGV.last)' "$r/loofah-2.25.3.gem" "$out/loofah"
ruby "$d/db_exit.rb" "$r/phase1" "$r/wbfacts.json" "$out/db" "$w" "$r/rails"
ruby "$d/init_read.rb" "$w" "$out/db" "$r/rev4" "$out/reader"
ruby "$d/init_tail.rb" "$w" "$out/db" "$r/rev4" "$out/reader/init.json" "$out/loofah" "$out/ctor"
ruby "$d/raw_exit.rb" "$out/db" "$out/raw"
ruby "$d/document_history.rb" "$out/raw" "$out/history"
ruby "$d/attribute_audit.rb" "$r/phase1" "$out/history" "$out/audit"
ruby "$d/effective.rb" "$out/history" "$out/effective"
echo "d815fa828166c262e48ef728ae1bd4de9ed88693624dd56a3c9e09c35707487a  $out/effective/effective.json" | sha256sum -c -
sha256sum "$out/audit/attributes.json" "$out/ctor/tails.json"
