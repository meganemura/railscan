#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
root=$(realpath "$1/appcopy")
mkdir "$2"
out=$(realpath "$2")
app="$out/appcopy"
mkdir "$app"
cp -a "$root"/{Gemfile,Gemfile.lock,Rakefile,Steepfile,app,bin,config,db,test,vendor} "$app/"
cat >"$app/app/services/relay_export.rb" <<'RB'
class RelayExport
  def relay(x) = StorageExport.new.unknown(x)
  def money = relay(Money.new(7))
  def number = relay(7)
  def digits = relay("007")
  def id = relay(Customer::Id[7])
  def opaque = relay(Object.new)
  def optional(flag) = relay(flag ? Money.new(1) : nil)
  def cents = money.cents
  def code = digits.upcase
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
diff -qr -x relay_export.rbs "$root/sig/sigfactory" "$app/sig/sigfactory"
cp -r "$1/effect" "$out/0"
cp "$app/sig/sigfactory/relay_export.rbs" "$out/0/sig/"
i=0
while test -d "$out/$i"; do
  for checker in scarp steep; do
    NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker-$i.json" "$out/$i/sig"
  done
  bundle exec ruby "$dir/relay_fixpoint.rb" "$app" "$out" "$i"
  i=$((i+1))
done
test "$i" = 4
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - "$out" <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
s = RelayExport.new
[nil,42,Money.new(1),Customer::Id[2],"07",Object.new,[],{},false].each { raise unless s.relay(_1).equal?(_1) }
raise unless s.cents == 7 && s.code == "007" && s.optional(false).nil? && Money === s.optional(true)
%w[scarp steep].each do |checker|
  passes = 4.times.map { JSON.parse(File.read("#{ARGV.first}/#{checker}-#{_1}.json")).first }
  passes.each_cons(2) do |a,b|
    raise unless b["entries"].empty? && a["calls"].map(&:first).tally == b["calls"].map(&:first).tally
    raise unless (a["calls"].select { _1[1] == "typed" } - b["calls"]).empty?
  end
  raise unless passes.last["calls"].all? { _1[1] == "typed" }
end
RB
)
