#!/usr/bin/env bash
# Run after attribute_replay.md, with compact and register directories supplied.
set -euo pipefail
d=$(dirname "$0")
r=$1
base=$2
register=$3
out=$4
mkdir "$out"
api="$out/api"
mkdir "$api"
rails=https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7
for f in capture tag output_safety; do
  curl -fsSL "$rails/actionview/lib/action_view/helpers/${f}_helper.rb" -o "$api/$f.rb"
done
curl -fsSL "$rails/actiontext/app/helpers/action_text/content_helper.rb" -o "$api/content.rb"
curl -fsSL "$rails/actiontext/lib/action_text/content.rb" -o "$api/content_model.rb"
while read -r sha gem; do
  curl -fsSL "https://rubygems.org/gems/$gem.gem" -o "$api/$gem.gem"
  echo "$sha  $api/$gem.gem" | sha256sum -c -
  ruby -rfileutils -rrubygems/package -e 'Gem::Package.new(ARGV.first).extract_files(ARGV.last)' "$api/$gem.gem" "$api/$gem"
done <<'GEMS'
e739a6e70c09f797688c6983fa79567ec1edc9becc30d55b3f7cc897b1825586 importmap-rails-2.0.1
fc47674736372780abd2a4dc0d84bef242f5ca156a457cd7fa6308291e397fcf turbo-rails-2.0.11
GEMS
ruby "$d/fixture_head.rb" verification/targets/writebook "$register" "$out/sites"
ruby "$d/view_projection.rb" "$base" "$r/wbfacts.json" "$out/project"
ruby "$d/view_api.rb" "$out/project" "$r/wbfacts.json" "$api" "$out/rails"
ruby "$d/view_chain.rb" "$out/rails" "$r/wbfacts.json" "$api" "$out/chain"
ruby "$d/view_more.rb" "$out/chain" "$r/wbfacts.json" "$api" "$out/more"
for f in request_forgery_protection content_security_policy; do
  curl -fsSL "$rails/actionpack/lib/action_controller/metal/$f.rb" -o "$api/$f.rb"
done
ruby "$d/view_request.rb" "$out/more" "$r/wbfacts.json" "$api" "$out/request"
ruby "$d/view_audit.rb" "$base" "$out/request" "$out/audit"
ruby "$d/effective.rb" "$out/request" "$out/effective"
sha256sum "$out/request/view.json" "$out/audit/all.json" "$out/sites/sites.json"
