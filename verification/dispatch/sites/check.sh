set -eu
d=$(dirname "$0")
root=${1:?pass pinned Lobsters directory}
out=$(mktemp -d)
echo "Research output in $out"
ruby "$d/sites.rb" "$root" "$d/targets.json" > "$out/sites.json"
ruby "$d/interval.rb" "$root" "$d/targets.json" > "$out/interval.jsonl"
ruby "$d/withdraw.rb" "$root" "$d/targets.json" > "$out/withdraw.json"
ruby -rjson -e '
  sites,graph = %w[sites withdraw].map { JSON.parse(File.read(File.join(ARGV.first,_1+".json"))) }
  raise unless [sites["files"],sites["gaps"].size,sites["defs"].size,sites["calls"].size] == [324,0,5,25]
  rows = File.readlines(File.join(ARGV.first,"interval.jsonl")).map { JSON.parse(_1) }
  raise unless rows.size == 11 && rows.count { _1["vm"].is_a?(Hash) } == 4
  raise unless [graph,sites,*rows].all? { _1.fetch("manifest") == sites.fetch("manifest") && _1.fetch("accepted") == false }
' "$out"
ruby "$d/interval_test.rb"
ruby "$d/factory_probe.rb" > "$out/factory.jsonl"
ruby "$d/domain_trial.rb" "$root" finder original
ruby "$d/compare.rb" "$root" > "$out/compare.jsonl"
ruby "$d/callback_trial.rb" "$root" > "$out/callback.json"
echo PASS
