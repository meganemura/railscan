set -eu
d=$PWD/verification/dispatch/derive
s=$(mktemp -d "$PWD/tmp/derive.XXXXXX")
echo "$s"
git archive HEAD:test/fixture/shop | tar -x -C "$s"
mkdir "$s/held"
mv "$s"/sig/*.rbs "$s/held/"
if [ "${1:-}" = callers ]; then cp "$d/dispatch_probe.rb" "$s/app/services/"; fi
mkdir -p "$s/.bundle"
printf '%s\n' "---" "BUNDLE_PATH: $PWD/tmp/shopbundle" > "$s/.bundle/config"
echo 'Sigfactory.types_from_bodies = true' >> "$s/config/sigfactory.rb"
(cd "$s"; ruby bin/rails db:schema:load)
bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.shift); exit Sigfactory::CLI.new.run(["rbs"])' "$s"
