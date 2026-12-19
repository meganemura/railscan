#!/usr/bin/env bash
set -euo pipefail
d=$(cd "$(dirname "$0")" && pwd)
app=$1
saved=$2
work=$3
case $4 in
  after)
    ruby "$d/logic_paths.rb" "$app" "$work/index" "$saved" "$work/full" "$work/after" "$work/logic"
    ruby "$d/tail_paths.rb" "$app" "$work/index" "$saved" "$work/logic" "$work/after" "$work/tail"
    PAGE_AUDIT=1 ruby "$d/return_ledger.rb" "$app" "$work/index" "$saved" "$work/tail"
    ;;
  cache)
    ruby "$d/host_returns.rb" "$app" "$work/index" "$saved" "$work/full" "$work/host"
    ruby "$d/return_ledger.rb" "$app" "$work/index" "$saved" "$work/host"
    ruby "$d/contract_paths.rb" "$app" "$work/index" "$saved" "$work/host" "$work/default"
    for gem in all wicked devise prawn will_paginate; do
      ASSUME_ARCHIVES=1 REVOKE="$gem" ruby "$d/contract_paths.rb" "$app" "$work/index" "$saved" "$work/host" "$work/$gem"
    done
    ruby -rjson -e '
      load_changes = ->(name){JSON.parse(File.read("#{ARGV[0]}/#{name}.json"))["changes"]}
      all=load_changes.call("all")
      raise unless all.size==6
      all.map{_1["gem"]}.uniq.each do |gem|
        raise gem unless load_changes.call(gem)==all.reject{_1["gem"]==gem}
      end' "$work"
    ruby "$d/return_ledger.rb" "$app" "$work/index" "$saved" "$work/all"
    ;;
  *) exit 1;;
esac
