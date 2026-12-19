#!/usr/bin/env bash
set -euo pipefail
r=$1
out=$2
d=$(dirname "$0")
mkdir "$out"
export LEAN_PATH="$out:$r/statusfull1"
lean -o "$out/AliasDispatch.olean" "$d/AliasDispatch.lean"
sed '/^def main/,$d' "$d/StatusBindings.lean" >"$out/BindingsCore.lean"
lean -o "$out/BindingsCore.olean" "$out/BindingsCore.lean"
ruby "$d/hook_impact.rb" "$r/sbind2.json" "$out/trials.json"
lean --run "$d/HookImpact.lean" "$r/sbind2.json" "$out/trials.json"
for name in instrumentation flash redirecting;do
  curl -fsSL "https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/actionpack/lib/action_controller/metal/$name.rb" -o "$out/$name.rb"
done
ruby "$d/redirect_chain.rb" "$out" "$out/chain.json"
lean --run "$d/RedirectChain.lean" "$out/chain.json"
sha256sum "$out/"*.json
for pair in HookImpact:HookCore StatusPrune:PruneCore;do
  file=$out/${pair#*:}
  sed '/^def main/,$d' "$d/${pair%:*}.lean" > "$file.lean"
  lean -o "$file.olean" "$file.lean"
done
lean --run "$d/HookCallers.lean" "$r/statusfull1/"{status,graph}.json "$r/sbind2.json" "$out/trials.json" > "$out/kept.log"
ruby "$d/hook_readback.rb" "$r/envelope1/cache" "$r/statusfull1/graph.json" "$out/kept.log" "$out/views"
ruby "$d/hook_effective.rb" "$r/envelope1/cache" "$out/views" "$out/effective"
ruby "$d/hook_copies.rb" "$out/views" "$out/effective" "$r/envelope1/libs"
mapfile -t libs < "$r/envelope1/libs"
for dest in "$out"/effective/*;do
  ruby "$d/effective.rb" "$dest" "$dest/effective" "${libs[@]}"
done
