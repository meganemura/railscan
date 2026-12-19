#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
f=verification/targets/lobsters/app/models/search.rb
echo "e5a770d7218b0b8eab8de38d9416699c2fc1c78f79cac53a2fac509d817ea02d  $f" |sha256sum -c -
ruby -rprism -e '
tree=Prism.parse_file(ARGV.first)
raise unless tree.success?
calls=[]
tree.value.breadth_first_search do |n|
  if Prism::CallNode===n && [:offset,:offset!].include?(n.name)
    calls<<[n.name,n.arguments.slice]
  end
  false
end
raise unless calls.sort==[[:offset,"(page - 1) * per_page"],[:offset!,"(page - 1) * per_page"]]
raise unless File.read(ARGV.first).include?("def per_page\n    20\n  end")
p calls' "$f"
LEAN_PATH="$PWD/$o" lean --run "$d/ReaderPage.lean" "$o"
