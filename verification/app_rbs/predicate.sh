#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
main=$(realpath "${1:?isolated main archive ea8278c2}")
d=$(realpath "${2:?directory containing exists_writer.rb}")
one=$(realpath "${3:?directory containing RouteCall.lean}")
m=$PWD/verification/app_rbs
mkdir -p tmp
s=$(mktemp -d "$PWD/tmp/predicate.XXXXXX")
echo "$s"
pin() { test "$(git hash-object "$1")" = "$2" || { echo "Changed input $1" >&2; exit 1; }; }
pin "$one/RouteCall.lean" f1b71840962aa92a59c0a4bd153ad09d10ece389
pin "$d/Normal.lean" 41da399d3cb52a529964cf10e84b2edbedf14976
pin "$d/exists_writer.rb" 72ef6b0676970f542321d72b105993a2cb9df296
pin "$d/../../../tmp/two/result_graph.rb" a8d1f64a386e3a8f20b3ca741d15e8d3030ed356
export LEAN_PATH="$s"
for file in verification/flow/{Minimality,Flow,Rename} "$one/RouteCall" "$d/Normal" "$m/Certificate" "$m/Replay" "$m/Shop" "$m/Predicate"; do
  lean -o "$s/${file##*/}.olean" "$file.lean"
done
unset DATABASE_URL
export RAILS_ENV=development BUNDLE_FROZEN=true
cp -R "$main/test/fixture/shop/." "$s/"
test ! -e "$s/db/development.sqlite3"
echo 'Sigfactory.types_from_bodies = true' >> "$s/config/sigfactory.rb"
cd "$main"
(cd "$s"; ruby bin/rails db:schema:load)
bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.shift); exit Sigfactory::CLI.new.run(["rbs"])' "$s"
(cd "$s"; ruby bin/rails runner "$d/exists.rb")
(cd "$s"; ruby bin/rails runner "$d/argument.rb")
bundle exec ruby -Ilib "$d/exists_writer.rb" "$s"
ruby "$m/predicate.rb" "$s" > "$s/Derived.lean"
cd "$m/../.."
lean "$s/Derived.lean"
cd "$main"
bundle exec ruby -Ilib "$d/check.rb" "$s"
echo PASS
