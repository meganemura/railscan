set -eu
d=$PWD/verification/dispatch/normal
s=$(mktemp -d "$PWD/tmp/exists.XXXXXX")
echo "$s"
git archive HEAD:test/fixture/shop | tar -x -C "$s"
mkdir -p "$s/.bundle"
printf '%s\n' "---" "BUNDLE_PATH: $PWD/tmp/shopbundle" > "$s/.bundle/config"
echo 'Sigfactory.types_from_bodies = true' >> "$s/config/sigfactory.rb"
(cd "$s"; ruby bin/rails db:schema:load)
bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.shift); exit Sigfactory::CLI.new.run(["rbs"])' "$s"
(cd "$s"; ruby bin/rails runner "$d/exists.rb")
(cd "$s"; ruby bin/rails runner "$d/argument.rb")
bundle exec ruby -Ilib "$d/exists_writer.rb" "$s"
bundle exec ruby -Ilib "$d/check.rb" "$s"
