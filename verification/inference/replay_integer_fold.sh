#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
app=$(head -1 "$1/setup.log")
bundle exec ruby "$dir/integer_fold.rb" "$app" "$2" "$3"
out=$(realpath "$3")
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$out/appcopy" >"$out/setup.log"
for checker in scarp steep; do
  export SIGFACTORY_CHECKER=$checker NOTED=1
  bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/direct/$checker.json" "$out/direct/sig"
  bundle exec ruby -Ilib "$dir/flow_audit.rb" "$out/appcopy" "$out/lowered/$checker.json" "$out/lowered/sig"
done
ruby -rjson - "$out" <<'RB'
%w[scarp steep].each do |checker|
  direct,lowered = %w[direct lowered].map { JSON.parse(File.read("#{ARGV.first}/#{_1}/#{checker}.json")).first }
  raise unless direct["entries"].size == 2 && lowered["entries"].empty?
  [direct,lowered].zip(%w[::BigDecimal ::Integer]).each do |r,expected|
    plus = r["calls"].zip(r["expressions"]).select { |c,_| c.first.first.end_with?("/shipping_quote.rb") && c.first[1]["line"] == 22 && c.first.last == "+" }
    raise unless plus.size == 3 && plus.all? { |_,e| e[1] == expected }
  end
end
RB
for variant in "$app" "$out/appcopy"; do
  (cd "$variant"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment - <<'RB'
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
q = ShippingQuote.new(Parcel.new(weight:5))
[[],[0],[1,2,-9],[2**130,-5]].product([{}, {extra:3}], [true,false]).each do |xs,kw,insured|
  actual = q.price(*xs,zone: :domestic,insured:,**kw) { |n| [n.class,n] }
  raise unless actual == [Integer,300+xs.sum+kw.values.sum+(insured ? 100 : 0)]
end
raise unless q.price(0.5,zone: :domestic) == 300.5
RB
)
done
