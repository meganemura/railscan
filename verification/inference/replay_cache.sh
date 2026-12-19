#!/usr/bin/env bash
# replay_context_graph output, sites, peer, new directory
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$4"
for i in {0..7}; do
  ruby -rjson - "$i" "$2/input/data.json" "$3/local/attributes.json" "$4" <<'RB'
i,data,attributes,out = ARGV
records,attrs = [data,attributes].map { JSON.parse(File.read(_1)) }
records.fetch("ledger").reject! { _1["name"] == "::WideValue" } if i.to_i[2] == 1
%w[total customer_id].each_with_index do |key,j|
  attrs.reject! { _1.values_at("model","column") == ["Order",key] } if i.to_i[j] == 1
end
File.write("#{out}/data#{i}.json",JSON.generate(records))
File.write("#{out}/facts#{i}.json",JSON.generate(attrs))
RB
  bundle exec ruby "$dir/context_graph.rb" "$1/appcopy" "$1/base" "$4/data$i.json" "$4/facts$i.json" "$4/$i"
done
bundle exec ruby "$dir/cache_matrix.rb" "$4"
