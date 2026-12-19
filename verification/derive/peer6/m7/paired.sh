#!/usr/bin/env bash
# scope.sh build dir, Writebook, rows.json, approval/TSV, fresh output
set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
(
  cd "$1"
  sed '/^def main/,$d' "$here/ScopeCalls.lean" >ScopeCore.lean
  lean -o ScopeCore.olean ScopeCore.lean
)
ruby "$here/paired.rb" "$2" "$3" "$4" "$5"
ruby - "$5" <<'RB'
dir=ARGV.first
%w[all paired other ids permit].zip([413,407,407,402,399]).each do |name,n|
  rows=File.readlines("#{dir}/#{name}.tsv").drop(1)
  raise unless rows.size==943 && rows.count{|x|!x.end_with?("\tuntyped\n")}==n
end
RB
