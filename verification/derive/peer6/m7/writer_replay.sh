#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
bash "$d/extended_replay.sh" "$o" "$2"
for t in extended_cuts search_sites writer_frame; do
  bash "$d/$t.sh" "$o"
done
ruby "$d/response_writer.rb" "$o"
lean "$d/ResponseWriter.lean"
ruby "$d/literal_overload.rb" "$o"
bash "$d/param_fetch.sh" "$o/pf"
lean "$d/NormalUnion.lean"
ruby "$d/normal_union.rb"
sha256sum "$o"/{search_sites,extended_effects,response}.json "$o"/literal/sig/response.rbs
