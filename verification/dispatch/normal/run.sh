set -eu
d=$PWD/verification/dispatch/normal
s=$(mktemp -d "$PWD/tmp/finder.XXXXXX")
echo "$s"
git archive HEAD:test/fixture/shop | tar -x -C "$s"
export BUNDLE_PATH="$PWD/tmp/shopbundle"
ruby "$d/setup.rb" "$1" "$s"
(cd "$s"; ruby bin/rails db:schema:load; ruby bin/rails runner 'JSON.parse(File.read("sites.json")).each { |name,key,*| k=name.constantize; k.connection.create_table(k.table_name){|t| t.string key} }')
unset BUNDLE_PATH
echo "---" > "$s/.bundle-config"
mkdir -p "$s/.bundle"
echo "BUNDLE_PATH: $PWD/tmp/shopbundle" >> "$s/.bundle-config"
mv "$s/.bundle-config" "$s/.bundle/config"
(cd "$s"; ruby bin/rails runner "$d/extend.rb"; ruby bin/rails runner "$d/replay.rb")
echo "Sigfactory.types_from_bodies = true" >> "$s/config/sigfactory.rb"
bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.shift); exit Sigfactory::CLI.new.run(["rbs"])' "$s"
bundle exec ruby -Ilib "$d/write.rb" "$s"
bundle exec ruby -Ilib "$d/check.rb" "$s"
