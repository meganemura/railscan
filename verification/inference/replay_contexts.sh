#!/usr/bin/env bash
# combined, normal sites, sites, peer, output
set -eu
dir=$(dirname "$(realpath "$0")")
root=$(realpath "$1/appcopy")
mkdir "$5"
out=$(realpath "$5")
app="$out/appcopy"
mkdir "$app" "$out/round"
cp -a "$root"/{Gemfile,Gemfile.lock,Rakefile,Steepfile,app,bin,config,db,test,vendor} "$app/"
cat >"$app/app/services/context_export.rb" <<'RB'
class ContextExport
  def untouched = WideExport.new.dynamic(nil, {field_2: "a"})
  def replaced = WideExport.new.dynamic(nil, {field_1: "hey"})
  def from_string = WideExport.new.dynamic(nil, {"field_1" => 99})
  def empty = WideExport.new.dynamic(nil, nil)
  def nullable = WideExport.new.dynamic(nil, {field_1: nil})
  def unread(x) = WideExport.new.dynamic(nil, {field_5: x})
  def external(x) = WideExport.new.dynamic(nil, x)
  def notes = ColumnExport.new.dynamic(:note)
  def customers = ColumnExport.new.dynamic(:customer_id)
  def unknown(column) = ColumnExport.new.dynamic(column)
  def labels = replaced.upcase
  def ids = customers.map { |total, customer| customer.value }
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
diff -qr -x context_export.rbs "$root/sig/sigfactory" "$app/sig/sigfactory"
cp -r "$2/sites" "$out/base"
cp "$app/sig/sigfactory/context_export.rbs" "$out/base/sig/"
for stage in base typed round/0 round/1; do
  case "$stage" in
    typed) bundle exec ruby "$dir/call_contexts.rb" "$app" "$out/base" "$3/input/data.json" "$4/local/attributes.json" "$out/typed";;
    round/0) bundle exec ruby "$dir/column_blocks.rb" "$app" "$out/typed" "$out/round/0";;
    round/1) bundle exec ruby "$dir/relay_fixpoint.rb" "$app" "$out/round" 0;;
  esac
  for checker in scarp steep; do
    NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$stage/$checker.json" "$out/$stage/sig"
    if [[ $stage == round/* ]]; then cp "$out/$stage/$checker.json" "$out/round/$checker-${stage##*/}.json"; fi
  done
done
bundle exec ruby "$dir/relay_fixpoint.rb" "$app" "$out/round" 1
test ! -d "$out/round/2"
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment "$dir/context_runtime.rb")
ruby -rjson - "$out" <<'RB'
%w[scarp steep].each do |checker|
  phases = %w[base typed round/0 round/1].map { JSON.parse(File.read("#{ARGV.first}/#{_1}/#{checker}.json")).first }
  phases.each_cons(2) do |a,b|
    raise unless b["entries"].empty? && a["calls"].map(&:first).tally == b["calls"].map(&:first).tally
    raise unless (a["calls"].select { _1[1] == "typed" } - b["calls"]).empty?
  end
end
RB
