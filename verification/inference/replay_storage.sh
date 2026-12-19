#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
root=$(head -1 "$1/setup.log")
source=$2/operation
facts=$(realpath "$1/local/attributes.json")
mkdir "$3"
out=$(realpath "$3")
app=$(realpath "$4/appcopy")
ln -s "$app" "$out/appcopy"
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment "$dir/storage_inputs.rb" "$facts" "$out/storage.json")
WRAPPERS=0 bundle exec ruby "$dir/storage_flow.rb" "$out" "$source"
WRAPPERS=1 bundle exec ruby "$dir/storage_flow.rb" "$out" "$source"
for checker in steep scarp; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$root" "$out/$checker-wrapped.json" "$source/sig" "$out"/{storage,wrapped}/sig
done
ruby -rjson - "$out" <<'RB'
%w[scarp steep].each do |checker|
  origin,*stages = JSON.parse(File.read("#{ARGV.first}/#{checker}-wrapped.json"))
  stages.each do |stage|
    raise unless stage["entries"].empty? && stage["calls"] == origin["calls"] && stage["expressions"] == origin["expressions"]
  end
end
RB
