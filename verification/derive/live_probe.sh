#!/usr/bin/env bash
# Clean shop, completed bundle, main checkout, flow_audit.rb, fresh output
set -euo pipefail
f=$(realpath "$(dirname "$0")")
s=$(realpath "$1")
b=$(realpath "$2")
main=$(realpath "$3")
audit=$(realpath "$4")
mkdir "$5"
d=$(realpath "$5")
(cd "$s"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby "$f/key_boot.rb" "$d/boot.json")
ruby "$f/live.rb" "$s" "$b" "$d/boot.json" "$d/live"
diff -qr "$b/keys/sig" "$d/live/actual"
mkdir -p "$d/probe"/{app,test}
cp -r "$s"/{.sigfactory,Steepfile} "$d/probe/"
cat >"$d/probe/app/readers.rb" <<'RB'
Order.new.id.certainly_missing
Customer.new.id.certainly_missing
RB
# Deliberately stale class-only withdrawal as an isolated negative control.
cp -r "$d/live/actual" "$d/stale"
ruby -e '
  path = ARGV.fetch(0)
  text = File.read(path)
  raise unless text.sub!("  def id: () -> ::Order::Id?", "  def id: () -> untyped")
  File.write(path,text)
' "$d/stale/order.rbs"
(
  cd "$main"
  unset NOTED
  for reader in scarp steep; do
    SIGFACTORY_CHECKER=$reader bundle exec ruby -Ilib "$audit" "$d/probe" "$d/$reader.json" \
      "$d/live/actual" "$d/stale" "$d/live/key"
  done
)
ruby -rjson -e '
  views = ARGV.map do |file|
    a,b,c = JSON.parse(File.read(file))
    raise unless a["entries"] == b["entries"] && a["entries"].length == 2
    raise unless c["entries"] == a["entries"].grep(/Customer::Id/) && c["entries"].one?
    raise unless c["calls"].any? { |k,t,_| k.last == "certainly_missing" && k[1]["line"] == 1 && t == "untyped" }
    [a,b,c].map { _1["entries"] }
  end
  raise unless views.first == views.last
' "$d"/{scarp,steep}.json
