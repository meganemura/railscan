#!/usr/bin/env bash
set -euo pipefail
d=$(cd "$(dirname "$0")" && pwd)
mkdir -p tmp
s=$(mktemp -d "$PWD/tmp/actions.XXXXXX")
echo "$s"
git archive HEAD:test/fixture/shop | tar -C "$s" -x
mkdir -p "$s/.bundle" "$s/app/controllers"
cp test/fixture/shop/.bundle/config "$s/.bundle/config"
mv "$s/sig" "$s-orig"
mv "$s/.sigfactory" "$s-facts"
echo 'Sigfactory.types_from_bodies = true' >"$s/config/sigfactory.rb"
sed -i '/require "rails"/a require "action_controller/railtie"' "$s/config/application.rb"
sed -e "1s/$/ < ActionController::Base/" -e "s/if denied/if request.get?/" "$d/model_probe.rb" >"$s/app/controllers/example_controller.rb"
unset DATABASE_URL
export RAILS_ENV=development
(cd "$s"; ruby bin/rails db:schema:load)
bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.shift); exit Sigfactory::CLI.new.run(["rbs"])' "$s"
(cd "$s"; ruby bin/rails runner "$d/paired_trials.rb")
bundle exec ruby -Ilib -I"${SCARP_LIB:?}" "$d/paired.rb" "$s"
bundle exec ruby "$d/retract.rb" "$s"
