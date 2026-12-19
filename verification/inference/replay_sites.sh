#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
app=$(realpath "$1/appcopy")
run=$(realpath "$1/run")
cols=$(realpath "$2/final/columns.json")
inv=$(realpath verification/derive/inventory.rb)
mkdir "$3"
out=$(realpath "$3")
(cd "$app"; SPARSE=1 RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment "$dir/data_parameters.rb" "$run/wide" "$out/input")
cp "$run/base/sig"/{address_export,wide_export}.rbs "$out/input/sig/"
cp "$run"/{scarp,steep}.json "$out/input/"
bundle exec ruby "$dir/sparse_data.rb" "$app" "$out/input" "$out/data"
diff -qr "$run/wide/sig" "$out/data/sig"
cd "$app"
export RAILS_ENV=test DATABASE_URL=sqlite3::memory:
bundle exec ruby -r./config/environment "$dir/remaining_sites.rb" "$inv" "$run" "$out/data" "$cols" "$out/sites.json"
NO_COLUMNS=1 bundle exec ruby -r./config/environment "$dir/remaining_sites.rb" "$inv" "$run" "$out/data" "$cols" "$out/no-columns.json"
bundle exec ruby -r./config/environment "$dir/remaining_examples.rb" "$out/sites.json" "$out/examples.json"
