#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
root=$(head -1 "$1/setup.log")
transport=$2
mkdir "$3"
out=$(realpath "$3")
app="$out/appcopy"
mkdir "$app"
cp -a "$root"/{Gemfile,Gemfile.lock,Rakefile,Steepfile,app,bin,config,db,test,vendor} "$app/"
mkdir -p "$app/app/services"
cat >"$app/app/services/key_export.rb" <<'RB'
class KeyExport
  def order_key = Order::Id.type.deserialize(41)
  def customer_key = Customer::Id.type.deserialize(41)
  def order_id = Order::Id[41]
  def customer_id = Customer::Id[41]
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
cp -r "$transport/operation" "$out/mono"
bundle exec ruby "$dir/product_flow.rb" "$app" "$transport" "$out/poly"
for i in mono poly; do cp "$app/sig/sigfactory/key_export.rbs" "$out/$i/sig/"; done
diff -qr -x key_export.rbs "$root/sig/sigfactory" "$app/sig/sigfactory"
audit_pair(){
  for checker in scarp steep; do
    NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker-$1.json" "$2/sig" "$3/sig"
  done
}
audit_pair before "$out/mono" "$out/poly"
bundle exec ruby "$dir/product_consumers.rb" "$app" "$out/out" "$out"/{scarp,steep}-before.json
audit_pair after "$out/out/0" "$out/out/1"
ruby -rjson - "$out" <<'RB'
%w[scarp steep].each do |checker|
  before,after = %w[before after].map { JSON.parse(File.read("#{ARGV.first}/#{checker}-#{_1}.json")) }
  before.zip(after).each do |a,b|
    raise unless b.fetch("entries").empty? && a.fetch("calls") == b.fetch("calls") && a.fetch("expressions") == b.fetch("expressions")
  end
end
RB
