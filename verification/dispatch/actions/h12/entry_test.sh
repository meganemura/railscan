#!/usr/bin/env bash
set -eu
d=$(dirname "$0")
root=$1
out=$2
check_entries() {
  bundle exec ruby "$d/story_exit.rb" "$root" "$out"
  ruby -rjson -e 'rows=JSON.parse(File.read(ARGV.first)).fetch("entries");p values=rows.select{|r|r["valid"]}.map{|r|r["line"]};raise unless values==ARGV.drop(1).map(&:to_i)' "$out/story-proof.json" "$@"
}
unset HOLD
check_entries 346 578 579
HOLD=callback_or_finder check_entries 578 579
HOLD=block_select check_entries 346 579
HOLD=no_symbol_username check_entries
HOLD=with_recursive bundle exec ruby "$d/threads.rb" "$root" "$out"
check_entries 578 579
bundle exec ruby "$d/threads.rb" "$root" "$out"
check_entries 346 578 579
