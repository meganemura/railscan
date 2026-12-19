#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
app=verification/targets/writebook
r=$1
base=$2
out=$3
src="$out/rails"
mkdir "$out"
mkdir "$src"
rails=https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/activerecord/lib/active_record
curl -fsSL "$rails/delegated_type.rb" -o "$src/delegated.rb"
for f in builder/singular_association builder/belongs_to singular_association belongs_to_association belongs_to_polymorphic_association; do
  curl -fsSL "$rails/associations/$f.rb" -o "$src/${f//\//_}.rb"
done
ruby "$d/role_state.rb" "$app" "$r/wbfacts.json" "$base" "$src" "$out/closed"
ruby "$d/role_state.rb" "$app" "$r/wbfacts.json" "$base" "$src" "$out/cut" unknown
ruby "$d/role_output.rb" "$out/closed" "$out/checked"
ruby "$d/role_flow.rb" "$app" "$out/closed" "$out/flow"
ruby "$d/digest_synthesis.rb" "$r/tx8" "$app" "$out/closed" "$out/final" "$r/digest4" "$r/rev4"
ruby "$d/effective.rb" "$out/final" "$out/effective"
ruby "$d/effective.rb" "$out/cut" "$out/cuteffective"
cmp "$out/effective/effective.json" "$out/cuteffective/effective.json"
sha256sum "$out/final/decoded.json" "$out/checked/checks.json" "$out/flow/edges.json"
ruby "$d/role_dispatch.rb" "$app" "$out/final" "$out/cut" "$out/withdraw"
sha256sum "$out/withdraw/deps.json"
