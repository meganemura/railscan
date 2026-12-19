#!/usr/bin/env bash
set -euo pipefail
r=$1
o=$2
d=$(dirname "$0")
mkdir "$o"
f=$r/wbfacts.json
root=$r/reqall2/merge
ledger=$r/ctx2/open/view.json
ruby "$d/inner_send.rb" "$f" "$r/allorigin1/predicted.json" "$root" "$o/inner.json"
ruby "$d/send_views.rb" "$f" "$root" "$o/inner.json" "$o/app"
ruby "$d/api_views.rb" "$f" "$ledger" "$o/app" "$o/inner.json" "$o/api"
ruby "$d/api_views.rb" "$f" "$ledger" "$o/api" "$o/inner.json" "$o/flash" "$r/ctx2/history/history_inputs.json" verification/targets/writebook
lean "$d/CacheResults.lean"
ruby "$d/cache_views.rb" "$f" "$o/flash" "$r" "$o/cache"
ruby "$d/send_joint.rb" "$root" "$o/inner.json" "$o/app" "$o/api" "$o/flash" "$o/cache" "$o/joint"
cp "$root/certificate.json" "$o/cache/"
ruby "$d/effective.rb" "$o/cache" "$o/cache/effective" logger forwardable tempfile
cmp "$root/effective/effective.json" "$o/cache/effective/effective.json"
ruby "$d/send_domain.rb" "$f" "$o/domain.json"
sed '/^def main/,$d' "$d/InnerSend.lean" >"$o/InnerCore.lean"
lean -o "$o/InnerCore.olean" "$o/InnerCore.lean"
LEAN_PATH="$o" lean --run "$d/SendDomain.lean" "$o/domain.json" "$o/joint/refs.json" "$o/joint/cert.json"
lean --run "$d/InnerSend.lean" "$o/joint/cert.json" "$o/joint/refs.json" joint
sha256sum "$o/cache/sig/_views.rbs" "$o/joint/"*.json "$o/domain.json"
