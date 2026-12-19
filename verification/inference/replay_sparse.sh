#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
root=$(head -1 "$1/setup.log")
mkdir "$3"
out=$(realpath "$3")
app="$out/appcopy"
mkdir "$app"
cp -a "$root"/{Gemfile,Gemfile.lock,Rakefile,Steepfile,app,bin,config,db,test,vendor} "$app/"
mkdir -p "$app/app/services"
ruby "$dir/wide_fixture.rb" "$app"
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
diff -qr -x wide_value.rbs -x wide_export.rbs "$root/sig/sigfactory" "$app/sig/sigfactory"
bundle exec ruby "$dir/product_flow.rb" "$app" "$2" "$out/base"
cp "$app"/sig/sigfactory/wide*.rbs "$out/base/sig/"
(cd "$app"; SPARSE=1 RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment "$dir/data_parameters.rb" "$out/base" "$out/input")
for stage in input output; do
  if [[ $stage == output ]]; then bundle exec ruby "$dir/sparse_data.rb" "$app" "$out/input" "$out/output"; fi
  for checker in scarp steep; do
    NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$stage/$checker.json" "$out/$stage/sig"
  done
done
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - "$out" <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
s = WideExport.new
x = Object.new
raise unless s.unknown(x).equal?(x) && s.dynamic(x,{field_1:x}).equal?(x)
raise unless [s.keep(x),s.replace(x),s.twice(x),s.independent(x)] == [31,42,"ABC","a"]
%w[scarp steep].each do |checker|
  a,b = %w[input output].map { JSON.parse(File.read("#{ARGV.first}/#{_1}/#{checker}.json")).first }
  raise unless a["entries"].empty? && b["entries"].empty? && a["calls"] == b["calls"]
end
RB
)
