#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
export LEAN_PATH
LEAN_PATH=$(realpath "${1:?predicate.sh output}")
d=$(realpath "${2:?directory containing plan.rb}")
lb=$(realpath "${3:-verification/targets/lobsters}")
ruby "$d/plan.rb" "$lb" >"$LEAN_PATH/direct.json"
# Pin inventory independently of local propagation. Span equality alone
# would allow swapping the owner and type, or duplicate definitions.
ruby -rjson -rdigest -e '
  file,root = ARGV
  text = File.binread(file)
  abort "different inventory" unless Digest::SHA256.hexdigest(text) == "18486a726b72f88590e35aa96a762c1f657031a2030b6bd34450fb5567f872fd"
  JSON.parse(text).each do |r|
    path = File.join(root,r.fetch("file"))
    abort path unless Digest::SHA256.file(path).hexdigest == r.fetch("digest")
  end
' "$LEAN_PATH/direct.json" "$lb"
lean --run verification/app_rbs/Direct.lean "$LEAN_PATH/direct.json" "$lb"
