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
ruby "$d/cases.rb" "$s/app/controllers/action_exit_probe_controller.rb"
unset DATABASE_URL
export RAILS_ENV=development
(cd "$s"; ruby bin/rails db:schema:load)
bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.shift); exit Sigfactory::CLI.new.run(["rbs"])' "$s"
(cd "$s"; ruby bin/rails runner "$d/trials.rb")
(cd "$s"; ruby bin/rails runner "$d/selected.rb")
bundle exec ruby -Ilib "$d/write.rb" "$s" "$s/conditional"
(
  cd "$s"
  mkdir -p api/action_controller held
  cp conditional/*.rbs api/
  sed '/^  def head:/s/-> untyped$/-> true/' sig/sigfactory/action_controller/head.rbs >api/action_controller/head.rbs
  ruby "$d/hold.rb"
)
bundle exec ruby -Ilib "$d/diagnostics.rb" "$s"
