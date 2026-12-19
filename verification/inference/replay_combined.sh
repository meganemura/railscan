#!/usr/bin/env bash
# peer, transport, product, scope, columns, relay, defaults, data, wide, new output
set -eu
dir=$(dirname "$(realpath "$0")")
root=$(head -1 "$1/setup.log")
mkdir "${10}"
out=$(realpath "${10}")
app="$out/appcopy"
mkdir "$app" "$out/relay"
ln -s "$(realpath "$6/appcopy")" "$out/relay/appcopy"
ln -s "$(realpath "$7")" "$out/relay/defaults"
cp -a "$root"/{Gemfile,Gemfile.lock,Rakefile,Steepfile,app,bin,config,db,test,vendor} "$app/"
mkdir -p "$app/app/services"
for prior in "$3" "$4" "$5" "$6" "$8" "$9"; do
  cp "$prior"/appcopy/app/services/*_export.rb "$app/app/services/"
done
cp "$9/appcopy/app/models/wide_value.rb" "$app/app/models/"
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
bundle exec ruby "$dir/combined_contracts.rb" "$app" "$out/run" "$2" "$3" "$4" "$5" "$out/relay" "$8" "$9"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/run/$checker.json" "$out"/run/{base,wide}/sig
done
bundle exec ruby "$dir/combined_report.rb" "$app" "$out/run"
