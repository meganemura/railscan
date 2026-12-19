#!/usr/bin/env bash
set -euo pipefail
d=$(cd "$(dirname "$0")" && pwd)
app=$1
saved=$2
seed=$3
out=$4
mode=$5
mkdir "$out"
mkdir "$out/base"
cp -r "$saved/full/sig" "$out/base/"
patch -s -p1 -d "$out/base" < "$seed"
ruby "$d/restore.rb" "$app" "$saved" "$out/index"
case "$mode" in
  after)
    ruby "$d/after_paths.rb" "$app" "$out/index" "$saved" "$out/after" "$out/base/sig/sigfactory"
    ruby "$d/page_paths.rb" "$app" "$out/index" "$saved" "$out/after" "$out/full"
    ;;
  cache)
    mv "$out/base/sig/sigfactory" "$out/index-projected"
    ruby "$d/cache_paths.rb" "$app" "$out/index" "$saved" "$out/full"
    ;;
  *) exit 1;;
esac
PAGE_AUDIT=1 ruby "$d/return_ledger.rb" "$app" "$out/index" "$saved" "$out/full"
