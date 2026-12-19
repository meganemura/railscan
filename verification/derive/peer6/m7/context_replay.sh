#!/usr/bin/env bash
# Inputs per view_replay.md. Provide fresh destination.
set -euo pipefail
d=$(dirname "$0")
base=$1
views=$2
facts=$3
out=$4
app=verification/targets/writebook
mkdir "$out"
api="$out/api"
mkdir "$api"
cp "$views/api/content.rb" "$api/content.rb"
rails=https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7
while read -r name path; do
  curl -fsSL "$rails/$path.rb" -o "$api/$name.rb"
done <<'RAILS'
buffers actionview/lib/action_view/buffers
capture actionview/lib/action_view/helpers/capture_helper
config railties/lib/rails/application/configuration
engine actiontext/lib/action_text/engine
attachment actiontext/lib/action_text/attachment
flash actionpack/lib/action_controller/metal/flash
cookies actionpack/lib/action_controller/metal/cookies
accessors activesupport/lib/active_support/core_ext/module/attribute_accessors
cache_helper actionview/lib/action_view/helpers/cache_helper
fragments actionpack/lib/abstract_controller/caching/fragments
RAILS
curl -fsSL https://rubygems.org/gems/rails-html-sanitizer-1.7.2.gem -o "$api/sanit.gem"
echo "a21ef45b7a6639fc8e2282473c547514cb86ae271616162a946bf89148fa2424  $api/sanit.gem" | sha256sum -c -
ruby -rfileutils -rrubygems/package -e 'Gem::Package.new(ARGV.first).extract_files(ARGV.last)' "$api/sanit.gem" "$api/sanit"
ruby "$d/view_config.rb" "$views/request" "$facts" "$api" "$out/config"
ruby "$d/request_history.rb" "$out/config" "$facts" "$api" "$out/history" "$app"
ruby "$d/view_mutation.rb" "$out/history" "$api" "$out/open"
ruby "$d/bounded_view.rb" "$out/history" "$out/open" "$out/bounded"
cp "$base/decoded.json" "$base/certificate.json" "$out/bounded/"
ruby "$d/record_echo.rb" "$app" "$facts" "$out/bounded" "$out/joined"
ruby "$d/view_audit.rb" "$base" "$out/joined" "$out/audit"
ruby "$d/fragment_tuple.rb" "$app" "$facts" "$out/joined" "$api" "$out/keys"
ruby "$d/effective.rb" "$out/joined" "$out/effective"
sha256sum "$out/joined/records.json" "$out/audit/all.json" "$out/keys/sites.json" "$out/effective/effective.json"
ruby "$d/fragment_cut.rb" "$out" "$out/cut"
ruby "$d/view_buffer.rb" "$out/joined" "$facts" "$api" "$out/final"
ruby "$d/view_audit.rb" "$base" "$out/final" "$out/finalaudit"
ruby "$d/effective.rb" "$out/final" "$out/finaleffective"
cmp "$out/effective/effective.json" "$out/finaleffective/effective.json"
sha256sum "$out/final/view.json" "$out/finalaudit/all.json"
