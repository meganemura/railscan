#!/usr/bin/env bash
# Disposable shop, bundle keys/sig, main checkout, flow_audit.rb, fresh directory
set -euo pipefail
f=$(realpath "$(dirname "$0")")
shop=$(realpath "$1")
sig=$(realpath "$2")
main=$(realpath "$3")
audit=$(realpath "$4")
mkdir "$5"
d=$(realpath "$5")
(cd "$shop"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby "$f/entry_probe.rb" "$d")
ruby "$f/entry_check.rb" "$d"
ruby "$f/entry_readers.rb" "$shop" "$sig" "$d"
(
  cd "$main"
  unset NOTED
  for reader in scarp steep; do
    SIGFACTORY_CHECKER=$reader bundle exec ruby -Ilib "$audit" "$d/probe" "$d/$reader-entry.json" \
      "$d/base" "$d/changed" "$d/unknown" "$d/protocol"
  done
)
ruby "$f/entry_audit.rb" "$d"
