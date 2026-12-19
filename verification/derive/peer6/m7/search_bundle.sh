#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
pkg=$2
bash "$d/reader_source.sh" "$o"
bash "$d/search_exit.sh" "$o"
bash "$d/attribute_sites.sh" "$o"
bash "$d/topic_vote.sh" "$o"
echo "d45130695d39b43d7e6a91f4d2ec66b388a8d822bae38de9b4de9a5fbde1f606  $pkg" |sha256sum -c -
gem unpack "$pkg" --target "$o/pkg"
ruby -I"$o/pkg/parslet-2.0.0/lib" "$d/search_bundle.rb" "$o"
rbs -I "$o/search_bundle.rbs" validate
sha256sum "$o"/{search_bundle.rbs,search_names.json}
lean --run "$d/Bundle.lean" "$o/bundle.json"
