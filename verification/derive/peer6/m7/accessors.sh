#!/usr/bin/env bash
# scope.sh build dir, root, peer rows, scope envelopes, new directory
set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
(
  cd "$1"
  sed '/^def main/,$d' "$here/Accessor.lean" >AccessorCore.lean
  lean -o AccessorCore.olean AccessorCore.lean
)
ruby "$here/accessors.rb" "$2" "$4" "$5"
ruby "$here/generate.rb" "$2" "$3" "$5"
for cut in generate_code retry_string_or_nil slot:742; do
  ruby "$here/accessors.rb" "$2" "$4" "$5/$cut" "$cut"
done
ruby - "$5" <<'RB'
dir=ARGV.first
full=File.readlines("#{dir}/combined.tsv")
raise unless full.size==944 && full.drop(1).count{|x|!x.end_with?("\tuntyped\n")}==386
{"generate_code"=>[615,616,627],"retry_string_or_nil"=>[700,701],"slot:742"=>[456,457]}.each do |cut,expected|
  # Project onto additions, keeping upstream input slots fixed.
  base=cut=="generate_code" ? full : File.readlines("#{dir}/envelopes.tsv")
  rows=File.readlines("#{dir}/#{cut}/envelopes.tsv")
  raise unless (1..944).select{|i|base[i-1]!=rows[i-1]}==expected
end
RB
