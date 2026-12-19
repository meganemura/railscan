#!/usr/bin/env bash
# Clean boot root, 44575e19 modules/sig, main checkout, 1522 flow_audit.rb, fresh output
set -euo pipefail
f=$(cd "$(dirname "$0")" && pwd)
root=$(realpath "$1")
base=$(realpath "$2")
main=$(realpath "$3")
audit=$(realpath "$4")
mkdir "$5"
d=$(realpath "$5")
ruby "$f/normalize.rb" "$root" "$base" "$d/norm2"
ruby "$f/normalize.rb" "$root" "$base" "$d/revoke" Customer.email
diff -qr "$base" "$d/revoke/sig"
(cd "$main"; bundle exec ruby -Ilib "$f/dsl_context.rb" "$root" "$d/norm2/sig" "$d/focus")
ruby "$f/tuple.rb" "$root" "$base" "$d/tuple" >"$d/controls.json"
ruby "$f/tuple.rb" "$root" "$d/focus/sig" "$d/joint" >"$d/joint.json"
cmp "$d"/{controls,joint}.json
ruby "$f/super_context.rb" "$d/focus/sig" "$d/parents" "$d/local"
for reader in scarp steep; do
  (
    cd "$main"
    unset NOTED
    export SIGFACTORY_CHECKER=$reader
    bundle exec ruby -Ilib "$audit" "$root" "$d/$reader-norm.json" "$base" "$d/norm2/sig"
    bundle exec ruby -Ilib "$audit" "$root" "$d/$reader-tuple.json" "$d/tuple"
    bundle exec ruby -Ilib "$audit" "$d/focus" "$d/$reader-focus.json" "$d/focus/sig" "$d/joint" "$d/parents" "$d/local"
  )
done
ruby "$f/dsl_audit.rb" "$root" "$d"
