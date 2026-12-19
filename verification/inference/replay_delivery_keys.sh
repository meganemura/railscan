#!/usr/bin/env bash
# replay_delivery_state output, ① attributes.json, new directory
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$3"
out=$(realpath "$3")
cp -r "$1/artifact" "$out/artifact"
ruby -rjson -e 'a=JSON.parse(File.read(ARGV.first));puts JSON.generate(a.select { _1["column"]=="id" })' "$2" >"$out/keys.json"
PLUCK_ONLY=1 bundle exec ruby "$dir/job_pluck.rb" "$out/artifact" "$out/artifact/sig/sigfactory" "$out/keys.json" "$out/keys"
cp -r "$out/keys/sig/." "$out/artifact/sig/sigfactory/"
for checker in scarp steep;do
  bash "$dir/delivery_run.sh" "$out/artifact" "$checker" state "$out/$checker-state" >"$out/$checker-state.log"
done
ruby -rjson - "$1" "$out" <<'RB'
%w[scarp steep].each do |checker|
  a,b = ARGV.map do |root|
    last = Dir["#{root}/#{checker}-state/*/report.json"].max_by { File.basename(File.dirname(_1)).to_i }
    JSON.parse(File.read(last))
  end
  raise unless a.values_at("sources","facts_sha","notes") == b.values_at("sources","facts_sha","notes")
  raise unless a["positions"].map { _1.take(3) } == b["positions"].map { _1.take(3) }
  changed = a["positions"].zip(b["positions"]).reject { |x,y| x == y }
  raise unless changed.size == 1 && changed.first.last.first.last == "pluck"
  raise unless b["state"].to_h.fetch(["::PurchaseJob","return","perform"]) == "::Array[::Order::Id]"
  raise unless b["summary"]["typed"] == a["summary"]["typed"]+1
end
RB
