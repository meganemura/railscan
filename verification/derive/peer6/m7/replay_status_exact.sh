#!/usr/bin/env bash
set -euo pipefail
r=tmp/r91
d=$(dirname "$0")
app=verification/targets/writebook
out=$1
root=$r/external3/cache
mkdir "$out"
bash "$d/generated_status.sh" "$app" "$r/macro1" "$out/generated"
export LEAN_PATH="$out"
compile() {
  sed '/^def main/,$d' "$d/$1.lean" >"$out/$2.lean"
  lean -o "$out/$2.olean" "$out/$2.lean"
}
compile GeneratedStatus GeneratedStatus
compile StatusCaller StatusCallerCore
ruby "$d/status_caller.rb" "$app" "$out/generated" "$root/effective" "$out/callers"
ruby "$d/read_status.rb" "$root" "$out/generated" "$r/reqall2/toggle" "$out/callers" "$out/status.json"
ruby "$d/status_receivers.rb" "$app" "$r/wbfacts.json" "$root" "$out/status.json" "$out/callers/sites.json" "$out/graph.json"
lean --run "$d/StatusExact.lean" "$out/status.json"
compile StatusExact StatusExactCore
lean "$d/StatusMachine.lean"
lean --run "$d/StatusClosure.lean" "$out/status.json" "$out/graph.json"
sha256sum "$out/status.json" "$out/graph.json"
compile StatusClosure StatusClosureCore
lean --run "$d/StatusPrune.lean" "$out/status.json" "$out/graph.json"
ruby "$d/status_hosts.rb" "$r/wbfacts.json" "$root" "$out/status.json" "$out/hosts.json"
lean --run "$d/StatusHosts.lean" "$out/status.json" "$out/graph.json" "$out/hosts.json"
