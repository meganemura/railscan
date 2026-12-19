#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
root=$(head -1 "$1/setup.log")
facts=$(realpath "$1/local/attributes.json")
mkdir "$2"
out=$(realpath "$2")
app="$out/appcopy"
mkdir "$app"
cp -a "$root"/{Gemfile,Gemfile.lock,Rakefile,Steepfile,app,bin,config,db,test,vendor} "$app/"
mkdir -p "$app/app/services"
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment "$dir/history_inputs.rb" "$facts" "$out/inputs.json" app/services/history_probes.rb)
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
diff -qr -x history_probes.rbs "$root/sig/sigfactory" "$app/sig/sigfactory"
