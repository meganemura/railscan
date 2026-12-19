# Run only in a private 1931 scratch tree. Keep registry keys conditional.
set -eu
d=$(cd "$(dirname "$0")" && pwd)
root=verification/targets/writebook
p=tmp/check1764
g=$p/sig/sigfactory
rails=tmp/locked1665
out=$PWD/${1:?relative output path}
mkdir "$out"
bundle exec ruby "$d/wb_included_phase.rb" "$root" tmp/wb194/full/facts.json "$rails/concern.rb" "$g" "$p/site1931.json" "$out/tree"
ruby "$d/wb_hook_projection.rb" "$rails" "$g" "$out/hooks"
ruby "$d/wb_eval_return.rb" "$rails/concern.rb" "$g/active_support/concern.rbs" "$out/concern.rbs"
ruby "$d/wb_serialized_result.rb" "$g/active_support" "$out/messages"
ruby "$d/wb_capture_result.rb" "$root" "$rails" "$g/action_view/helpers/navigation_helper.rbs" "$p/site1931.json" tmp/steep1989.json "$out/navigation_helper.rbs"
tree=$out/tree
mkdir -p "$tree"/{active_support,rails/railtie,action_view/helpers}
cp "$out"/hooks/{lazy_load_hooks,test_case}.rbs "$out"/messages/*.rbs "$out/concern.rbs" "$tree/active_support/"
cp "$out/hooks/configuration.rbs" "$tree/rails/railtie/"
cp "$out/navigation_helper.rbs" "$tree/action_view/helpers/"
(cd "$tree" && find . -type f) > "$out/files"
tar -C "$g" -cf "$out/base.tar" -T "$out/files"
trap 'tar -C "$g" -xf "$out/base.tar"' EXIT
cp -r "$tree/." "$g/"
export EXPECT_SINGLE=tmp/locked1665/strong_parameters.rb
export SCARP_RBS_DIR=$(bundle show rbs)
(cd "$p" && ../sc1755/target/debug/scarp check --format=json --calls --results --output="$out/scarp.json") || test $? = 1
bundle exec ruby -rsigfactory -rjson -e 'path,base,out=ARGV;fs=JSON.parse(File.read(base))["files"].select{|f|f["kind"]=="ruby"}.map{|f|f["path"]};project=Sigfactory::Project.new(path);rows=project.call_files(fs);File.write(out,JSON.generate(files:rows,failed:project.failed))' "$p" "$p/site1931.json" "$out/steep.json"
ruby "$d/span_delta.rb" "$p/site1931.json" "$out/scarp.json" "$out/ds.json"
ruby "$d/span_delta.rb" tmp/steep1989.json "$out/steep.json" "$out/dr.json"
