#!/usr/bin/env bash
# Same inputs as scalar.sh, reuse compiled NegotiationCore
set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
(
  cd "$1"
  sed '/^def main/,$d' "$here/Text.lean" >TextCore.lean
  lean -o TextCore.olean TextCore.lean
  sed -e '1s/import Text/import TextCore/' -e '/^#print axioms evalPut/q' "$here/Store.lean" >PutCore.lean
  echo 'end Store' >>PutCore.lean
  lean -o PutCore.olean PutCore.lean
)
mkdir "$6"
ruby "$here/scalar.rb" "$2" "$3" "$4" "$6" "$1" "$5" --nullable
# Withhold a supporting signature from the new rule only. Historical
# baseline stays fixed, and is not a regenerated dependency closure.
mkdir "$6/hold"
ruby "$here/scalar.rb" "$2" "$3" "$4" "$6/hold" "$1" "$5" --nullable slot:929
ruby -e 'a,b=ARGV.map{|p|File.readlines(p)};raise unless a.size==944 && b.size==944 && a.zip(b).each_index.select{|i|a[i]!=b[i]}==[926] && b[926].end_with?("\tuntyped\n")' "$6/slots.tsv" "$6/hold/slots.tsv"
