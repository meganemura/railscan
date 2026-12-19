#!/usr/bin/env bash
# prefix.sh output, Writebook, peer rows, strict slots, response-cut slots, fresh output
set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
(
  cd "$1"
  sed '/^def main/,$d' "$here/Negotiation.lean" >NegotiationCore.lean
  lean -DmaxHeartbeats=3000000 -o NegotiationCore.olean NegotiationCore.lean
)
mkdir "$6"
ruby "$here/scalar.rb" "$2" "$3" "$4" "$6" "$1" "$5"
mkdir "$6/revoke"
site=$(ruby -rjson -e 'puts JSON.parse(File.read(ARGV.first)).find{|r|r["line"]==925}.fetch("sites").last' "$6/ledger.json")
ruby "$here/scalar.rb" "$2" "$3" "$4" "$6/revoke" "$1" "$5" "$site"
ruby -e 'a,b=ARGV.map{|p|File.readlines(p)}; raise unless a.size==944 && b.size==944 && a.zip(b).each_index.select{|i|a[i]!=b[i]}==[924] && b[924].end_with?("\tuntyped\n")' "$6/slots.tsv" "$6/revoke/slots.tsv"
