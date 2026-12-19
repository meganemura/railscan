#!/usr/bin/env bash
set -euo pipefail
main=$(realpath "${1:?archive of ea8278c2}")
mkdir -p tmp
export BUNDLE_FROZEN=true RAILS_ENV=development
unset DATABASE_URL
s=$(mktemp -d "$PWD/tmp/clean.XXXXXX")
echo "$s"
cp -R "$main/test/fixture/shop/." "$s/"
test ! -f "$s/db/development.sqlite3"
mv "$s/sig" "$s-orig"
mv "$s/.sigfactory" "$s-original-facts"
echo "Sigfactory.types_from_bodies = true" > "$s/config/sigfactory.rb"
cd "$main"
(cd "$s"; ruby bin/rails db:schema:load)
bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.shift); exit Sigfactory::CLI.new.run(["rbs"])' "$s"
